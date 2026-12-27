#!/usr/bin/env python3
"""vex-winstate : mémoire de position/taille des fenêtres flottantes Hyprland.

- Lit la géométrie de toutes les fenêtres (Hyprland n'envoie aucun événement
  quand une fenêtre flottante bouge ou change de taille) et l'écrit dans
  ~/.config/vex-winstate/window-state.json, seulement quand elle a changé.
- À chaque `openwindow` : remet la taille/position/état sauvés (clé class + title,
  sinon la dernière fenêtre de la même class), puis recadre dans la zone utile.
- À chaque changement d'écran : recadre toutes les fenêtres flottantes.
"""
from __future__ import annotations

import json
import os
import select
import socket
import sys
import time
from dataclasses import dataclass
from pathlib import Path

STATE_FILE = Path(os.environ.get("XDG_CONFIG_HOME", Path.home() / ".config")) / "vex-winstate" / "window-state.json"
POLL_S = 1.0          # lecture de la géométrie (pas d'événement « move/resize » dans Hyprland)
DEBOUNCE_S = 0.3      # après un événement, avant de relire
TOP_DECORATION = 30  # MacShell: keep the external traffic-light titlebar below the menu bar.
MARGIN = 12           # marge quand on doit recadrer (= gaps_out de Vex)
CASCADE = 28         # décalage entre deux fenêtres qui s'ouvriraient au même endroit
MAX_TITLES = 20       # titres gardés par class (les titres d'éditeur changent sans arrêt)
# Fenêtres qui ont déjà leurs propres règles Hyprland.
EXCLUDED = {"", "org.vex.screensaver", "vex-screensaver"}
STATES = {0: "normal", 1: "maximized", 2: "fullscreen"}
FS_MODES = {"maximized": "maximized", "fullscreen": "fullscreen"}


@dataclass(frozen=True)
class Rect:
    x: int
    y: int
    w: int
    h: int


# ---------- logique pure (testée dans test_winstate.py) ----------

def work_area(mon: dict) -> Rect:
    """Zone utile d'un écran, en coordonnées logiques, hors barre et dock."""
    scale = mon.get("scale") or 1
    w, h = round(mon["width"] / scale), round(mon["height"] / scale)
    if mon.get("transform", 0) % 2:  # écran tourné de 90/270°
        w, h = h, w
    left, top, right, bottom = mon.get("reserved") or (0, 0, 0, 0)
    top += TOP_DECORATION
    return Rect(mon["x"] + left, mon["y"] + top, w - left - right, h - top - bottom)


def inside(r: Rect, wa: Rect) -> bool:
    return r.x >= wa.x and r.y >= wa.y and r.x + r.w <= wa.x + wa.w and r.y + r.h <= wa.y + wa.h


def clamp(r: Rect, wa: Rect) -> Rect:
    """Rentre la fenêtre entière (donc sa barre de titre) dans la zone utile."""
    if inside(r, wa):
        return r
    m = MARGIN if wa.w > 4 * MARGIN and wa.h > 4 * MARGIN else 0
    ax, ay, aw, ah = wa.x + m, wa.y + m, wa.w - 2 * m, wa.h - 2 * m
    w, h = min(r.w, aw), min(r.h, ah)
    x = min(max(r.x, ax), ax + aw - w)
    y = min(max(r.y, ay), ay + ah - h)
    return Rect(x, y, w, h)


def monitor_for(r: Rect, monitors: list[dict], saved_name: str | None, fallback_id: int | None) -> dict | None:
    """Écran sauvé s'il existe, sinon celui qui contient le centre, sinon celui de la fenêtre / le premier."""
    by_name = {m["name"]: m for m in monitors}
    if saved_name in by_name:
        return by_name[saved_name]
    cx, cy = r.x + r.w // 2, r.y + r.h // 2
    for m in monitors:
        wa = work_area(m)
        if wa.x <= cx < wa.x + wa.w and wa.y <= cy < wa.y + wa.h:
            return m
    for m in monitors:
        if m["id"] == fallback_id:
            return m
    focused = [m for m in monitors if m.get("focused")]
    return (focused or monitors or [None])[0]


def lookup(db: dict, cls: str, title: str) -> dict | None:
    entry = db.get(cls)
    if not entry:
        return None
    return entry["titles"].get(title) or entry.get("last")


def recall(db: dict, cls: str, title: str, alone: bool) -> dict | None:
    """Ce qu'il faut remettre à une fenêtre qui s'ouvre. L'application a déjà une fenêtre (alone=False) : le plein écran reste à
    celle-ci, et un titre inconnu est une nouvelle fenêtre ou un dialogue, qui garde sa propre taille."""
    if alone:
        return lookup(db, cls, title)
    rec = db.get(cls, {"titles": {}})["titles"].get(title)
    return rec and {**rec, "state": "normal"}


def cascade(r: Rect, others: list[Rect], wa: Rect) -> Rect:
    """Décale une fenêtre qui tomberait exactement sur une autre, en restant dans la zone utile."""
    def taken(p: Rect) -> bool:
        return any(abs(o.x - p.x) < CASCADE // 2 and abs(o.y - p.y) < CASCADE // 2 for o in others)
    spare_x, spare_y = wa.w - r.w + 1, wa.h - r.h + 1
    if spare_x <= CASCADE or spare_y <= CASCADE:
        return r  # presque toute la zone utile : pas de place pour décaler
    for i in range(1 + len(others) * 2):
        p = Rect(wa.x + (r.x - wa.x + i * CASCADE) % spare_x, wa.y + (r.y - wa.y + i * CASCADE) % spare_y, r.w, r.h)
        if not taken(p):
            return p
    return r


def remember(db: dict, cls: str, title: str, rec: dict) -> None:
    entry = db.setdefault(cls, {"last": None, "titles": {}})
    entry["last"] = rec
    titles = entry["titles"]
    titles.pop(title, None)
    titles[title] = rec  # le plus récent à la fin
    while len(titles) > MAX_TITLES:
        titles.pop(next(iter(titles)))


def load_db(path: Path = STATE_FILE) -> dict:
    """Fichier absent ou corrompu : on repart de zéro (il sera réécrit au prochain changement)."""
    try:
        data = json.loads(path.read_text())
        if isinstance(data, dict) and isinstance(data.get("windows"), dict):
            return data["windows"]
        path.unlink()  # format inattendu : on jette
    except ValueError:
        path.unlink(missing_ok=True)  # JSON corrompu : on jette, il sera recréé
    except OSError:
        pass
    return {}


def save_db(db: dict, path: Path = STATE_FILE) -> None:
    path.parent.mkdir(parents=True, exist_ok=True)
    tmp = path.with_suffix(".tmp")
    tmp.write_text(json.dumps({"version": 1, "windows": db}, indent=1, ensure_ascii=False))
    tmp.replace(path)  # écriture atomique : jamais de fichier à moitié écrit


# ---------- Hyprland ----------

def hypr_dir() -> Path:
    return Path(os.environ["XDG_RUNTIME_DIR"]) / "hypr" / os.environ["HYPRLAND_INSTANCE_SIGNATURE"]


def hypr(cmd: str) -> str:
    """Requête sur .socket.sock. Hyprland ne ferme pas toujours la connexion : timeout court."""
    with socket.socket(socket.AF_UNIX) as s:
        s.settimeout(1.0)
        s.connect(str(hypr_dir() / ".socket.sock"))
        s.sendall(cmd.encode())
        out = b""
        while True:
            try:
                chunk = s.recv(65536)
            except socket.timeout:
                break
            if not chunk:
                break
            out += chunk
            if cmd.startswith("j/"):
                try:
                    json.loads(out)
                    break
                except ValueError:
                    continue
        return out.decode(errors="replace")


def hypr_json(what: str) -> list[dict]:
    try:
        data = json.loads(hypr("j/" + what))
        return data if isinstance(data, list) else []
    except (OSError, ValueError):
        return []


def dispatch(lua: str) -> None:
    try:
        reply = hypr("dispatch " + lua).strip()
        if reply != "ok":
            print(f"vex-winstate: dispatch refusé : {lua} -> {reply}", file=sys.stderr)
    except OSError as e:
        print(f"vex-winstate: {e}", file=sys.stderr)


def tracked(c: dict) -> bool:
    return c.get("mapped", True) and c.get("floating") and c.get("class", "") not in EXCLUDED


def apply_rect(addr: str, cur: Rect, new: Rect) -> None:
    w = f'window = "address:{addr}"'
    if (new.w, new.h) != (cur.w, cur.h):  # resize d'abord : il garde le centre et déplace la fenêtre
        dispatch(f"hl.dsp.window.resize({{ {w}, x = {new.w}, y = {new.h} }})")
    if (new.x, new.y) != (cur.x, cur.y) or (new.w, new.h) != (cur.w, cur.h):
        dispatch(f"hl.dsp.window.move({{ {w}, x = {new.x}, y = {new.y} }})")


class Daemon:
    def __init__(self) -> None:
        self.db = load_db()
        self.titles: dict[str, str] = {}  # adresse -> dernier titre vu

    def snapshot(self) -> None:
        """Mémorise la géométrie des fenêtres flottantes ; écrit le fichier si quelque chose a changé."""
        monitors = hypr_json("monitors")
        before = json.dumps(self.db, sort_keys=True)
        for c in hypr_json("clients"):
            if not tracked(c) or c["workspace"]["name"].startswith("special:"):
                continue  # special: = fenêtre réduite / scratchpad, on garde sa dernière vraie place
            cls, title = c["class"], c["title"]
            state = STATES.get(c.get("fullscreen", 0), "normal")
            old = lookup(self.db, cls, title) or {}
            if state == "normal":
                x, y = c["at"]
                w, h = c["size"]
                # écran = celui qui contient la fenêtre (c["monitor"] = écran du workspace, pas forcément le même)
                mon = monitor_for(Rect(x, y, w, h), monitors, None, c["monitor"])
                rec = {"x": x, "y": y, "width": w, "height": h, "monitor": mon and mon["name"], "state": state}
            elif old:  # maximisé/plein écran : on garde la taille normale pour pouvoir y revenir
                rec = {**old, "state": state}
            else:
                continue
            remember(self.db, cls, title, rec)
        if json.dumps(self.db, sort_keys=True) != before:
            try:
                save_db(self.db)
            except OSError as e:
                print(f"vex-winstate: écriture impossible : {e}", file=sys.stderr)

    def close_snapshot(self, payload: str) -> None:
        """Dernière géométrie envoyée par Hyprland avant la disparition de la fenêtre."""
        try:
            c = json.loads(payload)
            if not isinstance(c, dict):
                return
            cls, title = c.get("class"), c.get("title")
            at, size = c.get("at"), c.get("size")
            if (not isinstance(cls, str) or not cls or cls in EXCLUDED or
                    not isinstance(title, str) or not isinstance(c.get("monitor"), str) or
                    not isinstance(at, list) or not isinstance(size, list) or len(at) != 2 or len(size) != 2 or
                    not all(type(v) is int and abs(v) <= 131072 for v in at + size) or
                    min(size) <= 0 or type(c.get("fullscreen")) is not int or c["fullscreen"] not in STATES):
                return
            state = STATES[c["fullscreen"]]
            old = lookup(self.db, cls, title)
            if state == "normal":
                monitors = hypr_json("monitors")
                fallback = next((m["id"] for m in monitors if m["name"] == c["monitor"]), None)
                mon = monitor_for(Rect(*at, *size), monitors, None, fallback)
                rec = {"x": at[0], "y": at[1], "width": size[0], "height": size[1], "monitor": mon["name"] if mon else c["monitor"], "state": state}
            elif old:
                rec = {**old, "state": state}
            else:
                return
            remember(self.db, cls, title, rec)
            save_db(self.db)
        except (ValueError, OSError) as e:
            print(f"vex-winstate: géométrie de fermeture ignorée : {e}", file=sys.stderr)

    def restore(self, addr: str) -> None:
        clients = hypr_json("clients")
        c = next((c for c in clients if c["address"] == addr), None)
        if not c or not tracked(c) or c.get("fullscreen", 0):
            return
        monitors = hypr_json("monitors")
        cur = Rect(*c["at"], *c["size"])
        siblings = [o for o in clients if o["class"] == c["class"] and o["address"] != addr and o.get("mapped", True)]
        rec = recall(self.db, c["class"], c["title"], alone=not siblings)
        target = Rect(rec["x"], rec["y"], rec["width"], rec["height"]) if rec else cur
        mon = monitor_for(target, monitors, rec and rec.get("monitor"), c["monitor"])
        if mon:
            target = clamp(target, work_area(mon))
            if rec:
                target = cascade(target, [Rect(*o["at"], *o["size"]) for o in siblings], work_area(mon))
            if rec and c["monitor"] != mon["id"]:
                workspace = mon.get("activeWorkspace", {})
                if workspace.get("id", 0) > 0 and not workspace.get("name", "").startswith("mac-fullscreen:"):
                    dispatch(f'hl.dsp.window.move({{ window = "address:{addr}", workspace = "{workspace["id"]}", follow = false }})')
                    c = next((w for w in hypr_json("clients") if w["address"] == addr), c)
                    cur = Rect(*c["at"], *c["size"])
        apply_rect(addr, cur, target)
        if rec and rec.get("state") in FS_MODES:
            dispatch(f'hl.dsp.window.fullscreen({{ window = "address:{addr}", mode = "{FS_MODES[rec["state"]]}" }})')

    def reclamp_all(self) -> None:
        """Écran ajouté/retiré/résolution changée : plus aucune fenêtre hors écran."""
        monitors = hypr_json("monitors")
        for c in hypr_json("clients"):
            if not tracked(c) or c.get("fullscreen", 0):
                continue
            cur = Rect(*c["at"], *c["size"])
            mon = monitor_for(cur, monitors, None, c["monitor"])
            if mon:
                apply_rect(c["address"], cur, clamp(cur, work_area(mon)))

    def run(self) -> None:
        ev = socket.socket(socket.AF_UNIX)
        ev.connect(str(hypr_dir() / ".socket2.sock"))
        buf = b""
        next_poll = 0.0
        reclamp_at = None
        while True:
            now = time.monotonic()
            deadlines = [next_poll] + ([reclamp_at] if reclamp_at else [])
            ready, _, _ = select.select([ev], [], [], max(0.0, min(deadlines) - now))
            if ready:
                chunk = ev.recv(65536)
                if not chunk:
                    raise ConnectionError("socket2 fermé (Hyprland quitté)")
                buf += chunk
                *lines, buf = buf.split(b"\n")
                for line in lines:
                    name, _, data = line.decode(errors="replace").partition(">>")
                    if name == "custom" and data.startswith("macshell-window-close,"):
                        self.close_snapshot(data.split(",", 1)[1])
                    elif name == "openwindow":
                        self.restore("0x" + data.split(",", 1)[0])
                        next_poll = time.monotonic() + DEBOUNCE_S
                    elif name in ("monitoradded", "monitorremoved", "configreloaded"):
                        reclamp_at = time.monotonic() + 0.5  # laisser Hyprland replacer ses écrans
                    elif name in ("closewindow", "fullscreen", "changefloatingmode", "movewindowv2"):
                        next_poll = min(next_poll, time.monotonic() + DEBOUNCE_S)
                    # closewindow : la géométrie vient du dernier relevé (la fenêtre n'existe plus)
            now = time.monotonic()
            if reclamp_at and now >= reclamp_at:
                reclamp_at = None
                self.reclamp_all()
            if now >= next_poll:
                self.snapshot()
                next_poll = now + POLL_S


def main() -> None:
    if not os.environ.get("HYPRLAND_INSTANCE_SIGNATURE"):
        sys.exit("vex-winstate: pas de session Hyprland (HYPRLAND_INSTANCE_SIGNATURE vide)")
    while hypr_dir().exists():  # dossier supprimé = Hyprland quitté : on s'arrête aussi
        try:
            Daemon().run()
        except (OSError, ConnectionError) as e:
            print(f"vex-winstate: {e} ; nouvel essai dans 2 s", file=sys.stderr)
            time.sleep(2)


if __name__ == "__main__":
    main()
