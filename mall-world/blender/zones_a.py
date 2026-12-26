"""The ground floor: where the dream starts.  Clothing store, concourse, fountain court, food court."""
from lib import *      # noqa: F401,F403
import materials       # noqa: F401

H_CON, H_STORE, H_COURT, GAP_H = 4.8, 3.6, 9.0, 3.1


def yaw3(a):
    """Blender heading (0 = +X, anticlockwise) -> three.js rotation.y for a model that faces +Z."""
    return round(a + math.pi / 2, 4)


def person(kind, who, x=0.0, y=0.0, a=0.0, path=None, h=0.0, **kw):
    """Somebody for the game to put here.  kind: walk | browse | sit | eat | idle | staff ...  h = height of their floor above the zone's."""
    z = Zone.cur
    d = {"k": kind, "who": who, "y": round(z.off.z + h, 3)}
    if path:
        d["path"] = [[z.P(px, py)[0], z.P(px, py)[2]] for (px, py) in path]
    else:
        p = z.P(x, y)
        d["p"] = [p[0], p[2]]
        d["yaw"] = yaw3(a)
    d.update(kw)
    z.meta.setdefault("people", []).append(d)
    return d


def island(x0, y0, x1, y1, m="shelf_boxes", h=1.35):
    """Free-standing double-sided shelf unit."""
    long_x = (x1 - x0) > (y1 - y0)
    fm = {"y-": m, "y+": m} if long_x else {"x-": m, "x+": m}
    baked.box(x0, y0, 0, x1, y1, h, "dark", skip="z-", mats=fm, solid=True)


def shopfront_trim(cx, yf, side, w=6.0, gated=False):
    """Metal trim round a shop opening, the sign box above it, and the grille if it is shut."""
    f = yf - side * (T / 2 + 0.01)          # concourse face
    for sx in (-1, 1):
        x = cx + sx * w / 2
        props.box(x - 0.05, min(f, f - side * 0.04), 0, x + 0.05, max(f, f - side * 0.04), GAP_H, "metal", skip="z-")
    props.box(cx - w / 2, min(yf - T / 2, yf + T / 2), GAP_H - 0.12, cx + w / 2, max(yf - T / 2, yf + T / 2), GAP_H, "metal_dark", skip="z+")
    props.box(cx - 2.5, min(f, f - side * 0.07), GAP_H + 0.22, cx + 2.5, max(f, f - side * 0.07), GAP_H + 1.12, "dark")
    if gated:
        yg = yf + side * 0.04
        pts = [(cx - w / 2, yg, 0), (cx + w / 2, yg, 0), (cx + w / 2, yg, GAP_H - 0.12), (cx - w / 2, yg, GAP_H - 0.12)]
        gates.poly(pts if side > 0 else pts[::-1], "gate", two_sided=True)
        collide(cx - w / 2, yf - 0.12, cx + w / 2, yf + 0.12)


def fit_out(xa, xb, yf, yb, side, kind, accent):
    """Stock a shop.  yf = front wall line, yb = back wall line."""
    cx = (xa + xb) / 2
    ylo, yhi = min(yf, yb), max(yf, yb)
    inner = yb - side * T / 2
    shelf = {"clothes": "shelf_clothes", "books": "shelf_books", "candles": "shelf_candles", "records": "shelf_records"}.get(kind, "shelf_boxes")
    shelves_x(xa + 0.6, xb - 0.6, inner, -side, m=shelf)
    for sx_, sd in ((xa + T / 2, +1), (xb - T / 2, -1)):
        shelves_y(ylo + 2.0, yhi - 0.7, sx_, sd, m=shelf)
    mid = (yf + yb) / 2
    # till near the front, to one side
    tx = xb - 2.2
    ty = yf + side * 1.6
    baked.box(tx - 0.9, ty - 0.35, 0, tx + 0.9, ty + 0.35, 0.95, "counter", skip="z-", mats={"z+": "laminate"}, solid=True)
    props.box(tx - 0.2, ty - 0.18, 0.95, tx + 0.2, ty + 0.18, 1.17, "metal_dark", skip="z-")            # the till
    props.box(tx - 0.16, ty - 0.19 * side - 0.005, 1.17, tx + 0.16, ty - 0.19 * side + 0.005, 1.36, "dark")
    if kind == "clothes":
        for (rx, ry, al) in ((cx - 2.2, mid - 1.4 * side, "x"), (cx + 0.6, mid - 0.6 * side, "y"), (cx - 2.0, mid + 1.8 * side, "y"), (cx + 0.8, mid + 2.4 * side, "x")):
            rack(rx, ry, al)
        # a table of folded things
        props.box(cx - 3.2, yf + side * 2.0 - 0.5, 0, cx - 1.6, yf + side * 2.0 + 0.5, 0.72, "wood_pale", skip="z-")
        collide(cx - 3.2, yf + side * 2.0 - 0.5, cx - 1.6, yf + side * 2.0 + 0.5)
        for k in range(8):
            px, py = cx - 3.0 + (k % 4) * 0.36, yf + side * 2.0 - 0.24 + (k // 4) * 0.48
            props.box(px, py - 0.15, 0.72, px + 0.3, py + 0.15, 0.72 + random.uniform(0.05, 0.16), "cloth_%d" % random.randrange(8), skip="z-")
    elif kind == "books":
        for ox in (-1.9, 0.5):
            island(cx + ox - 0.3, mid - 2.0, cx + ox + 0.3, mid + 2.0, "shelf_books")
        props.box(cx - 3.4, yf + side * 1.8 - 0.45, 0, cx - 2.2, yf + side * 1.8 + 0.45, 0.7, "wood", skip="z-")
        collide(cx - 3.4, yf + side * 1.8 - 0.45, cx - 2.2, yf + side * 1.8 + 0.45)
        for k in range(5):
            props.box(cx - 3.3 + k * 0.22, yf + side * 1.8 - 0.3, 0.7, cx - 3.12 + k * 0.22, yf + side * 1.8 + 0.3, 0.7 + random.uniform(0.04, 0.2), "cloth_%d" % random.randrange(8), skip="z-")
    elif kind == "candles":
        for (px, py) in ((cx - 2.0, mid - 1.0 * side), (cx + 0.4, mid + 1.4 * side), (cx - 1.4, mid + 2.6 * side)):
            props.cyl(px, py, 0, 0.78, 0.62, "wood", segs=18)
            collide(px - 0.55, py - 0.55, px + 0.55, py + 0.55)
            for k in range(9):
                a = k * 2.4
                r = 0.12 + 0.045 * k
                props.cyl(px + math.cos(a) * r, py + math.sin(a) * r, 0.78, 0.78 + random.uniform(0.06, 0.24), random.uniform(0.025, 0.05),
                          random.choice(["paper", "cloth_0", "cloth_7", "cloth_2"]), segs=8)
    elif kind == "records":
        for ox in (-2.4, -0.4, 1.6):
            baked.box(cx + ox - 0.45, mid - 2.0, 0, cx + ox + 0.45, mid + 2.0, 0.9, "wood", skip="z-", solid=True)
            for k in range(14):
                yy = mid - 1.9 + k * 0.27
                props.box(cx + ox - 0.4, yy, 0.9, cx + ox + 0.4, yy + 0.03, 0.9 + random.uniform(0.2, 0.28), "cloth_%d" % random.randrange(8), skip="z-")
    else:
        for ox in (-2.2, 0.2):
            island(cx + ox - 0.3, mid - 2.0, cx + ox + 0.3, mid + 2.0, "shelf_boxes")


def glass_doors(x, y0, y1, h=2.7, facing=+1, leaves=4, far=3.0):
    """A bank of glass entrance doors in a wall along Y at x, with white daylight beyond them."""
    n = leaves
    for k in range(n + 1):
        yy = y0 + (y1 - y0) * k / n
        props.box(x - 0.05, yy - 0.04, 0, x + 0.05, yy + 0.04, h, "metal", skip="z-")
    props.box(x - 0.05, y0, 2.15, x + 0.05, y1, 2.22, "metal")
    props.box(x - 0.05, y0, h - 0.07, x + 0.05, y1, h, "metal")
    for k in range(n):
        ya, yb_ = y0 + (y1 - y0) * k / n + 0.04, y0 + (y1 - y0) * (k + 1) / n - 0.04
        ym = yb_ - 0.1 if k % 2 == 0 else ya + 0.1
        props.box(x + 0.05 * facing, ym - 0.015, 0.95, x + 0.11 * facing, ym + 0.015, 1.25, "chrome")        # pull handle
    glass.poly([(x, y0, 0), (x, y1, 0), (x, y1, h), (x, y0, h)], "glass", two_sided=True)
    # vestibule and the blown-out light beyond
    xo = x - facing * far
    xa, xb = min(x, xo), max(x, xo)
    baked.rect_up(xa, y0, xb, y1, 0, "floor_tile")
    baked.rect_down(xa, y0, xb, y1, h, "ceiling_plain")
    baked.box(xa, y0 - 0.1, 0, xb, y0, h, "wall", skip="z-z+x-x+y-")
    baked.box(xa, y1, 0, xb, y1 + 0.1, h, "wall", skip="z-z+x-x+y+")
    blockers.box(xa - 0.3, y0 - 0.3, h + 0.02, xb + 0.1, y1 + 0.3, h + 0.3, "dark")
    blockers.box(xa - 0.3, y0 - 0.3, -0.1, xb, y0 - 0.1, h + 0.3, "dark")
    blockers.box(xa - 0.3, y1 + 0.1, -0.1, xb, y1 + 0.3, h + 0.3, "dark")
    pts = [(xo, y0, 0), (xo, y1, 0), (xo, y1, h), (xo, y0, h)]
    emit.poly(pts if facing > 0 else pts[::-1], "daylight_soft")
    blockers.box(xo - facing * 0.3, y0 - 0.3, -0.1, xo - facing * 0.05, y1 + 0.3, h + 0.3, "dark")
    for k in range(n + 1):      # second set of frames, silhouetted against the light
        yy = y0 + (y1 - y0) * k / n
        props.box(xo + facing * 0.25, yy - 0.04, 0, xo + facing * 0.33, yy + 0.04, h, "metal_dark", skip="z-")
    props.box(xo + facing * 0.25, y0, 2.15, xo + facing * 0.33, y1, 2.22, "metal_dark")
    collide(x - 0.15, y0, x + 0.15, y1)


def fountain(cx=0.0, cy=0.0):
    """Round tiled basin, two tiers, still water."""
    prof = [(3.3, 0.0), (3.3, 0.5), (3.15, 0.58), (2.85, 0.58), (2.8, 0.42)]
    baked.lathe(cx, cy, prof, "floor_band", segs=40)
    emit_water = Zone.cur.g["glass"]
    emit_water.lathe(cx, cy, [(0.0, 0.43), (2.8, 0.43)], "water", segs=40)
    baked.lathe(cx, cy, [(2.8, 0.0), (2.8, 0.01), (0.0, 0.01)], "stone", segs=40)      # the basin floor under the water
    baked.lathe(cx, cy, [(1.2, 0.0), (1.2, 1.0), (1.32, 1.08), (1.32, 1.14), (1.05, 1.14), (1.02, 1.02)], "stone", segs=28)
    emit_water.lathe(cx, cy, [(0.0, 1.05), (1.03, 1.05)], "water_top", segs=28)
    props.lathe(cx, cy, [(0.26, 1.0), (0.2, 1.5), (0.14, 1.9), (0.42, 2.05), (0.46, 2.12), (0.1, 2.14), (0.0, 2.3)], "stone", segs=16)
    for a in range(16):       # collider ring approximating the basin
        c, s = math.cos(a * math.pi / 8) * 2.7, math.sin(a * math.pi / 8) * 2.7
        collide(cx + c - 0.72, cy + s - 0.72, cx + c + 0.72, cy + s + 0.72)
    collide(cx - 2.3, cy - 2.3, cx + 2.3, cy + 2.3)


def cabinet(x, y, facing, n=[0]):
    """Arcade machine."""
    w, d = 0.38, 0.42
    baked.box(x - (d if facing in "ew" else w), y - (w if facing in "ew" else d), 0,
              x + (d if facing in "ew" else w), y + (w if facing in "ew" else d), 1.85, "black", skip="z-", solid=True)
    s = "screen_%d" % (n[0] % 5); n[0] += 1
    e = d + 0.01
    if facing == "s":
        emit.poly([(x - 0.28, y - e, 1.0), (x + 0.28, y - e, 1.0), (x + 0.28, y - e, 1.45), (x - 0.28, y - e, 1.45)], s)
        emit.poly([(x - 0.33, y - e, 1.6), (x + 0.33, y - e, 1.6), (x + 0.33, y - e, 1.78), (x - 0.33, y - e, 1.78)], "neon_yellow")
    elif facing == "n":
        emit.poly([(x + 0.28, y + e, 1.0), (x - 0.28, y + e, 1.0), (x - 0.28, y + e, 1.45), (x + 0.28, y + e, 1.45)], s)
        emit.poly([(x + 0.33, y + e, 1.6), (x - 0.33, y + e, 1.6), (x - 0.33, y + e, 1.78), (x + 0.33, y + e, 1.78)], "neon_pink")
    elif facing == "w":
        emit.poly([(x - e, y + 0.28, 1.0), (x - e, y - 0.28, 1.0), (x - e, y - 0.28, 1.45), (x - e, y + 0.28, 1.45)], s)
        emit.poly([(x - e, y + 0.33, 1.6), (x - e, y - 0.33, 1.6), (x - e, y - 0.33, 1.78), (x - e, y + 0.33, 1.78)], "neon_teal")


def build_mall():
    info = {}
    SLOTS_W = [(-46, -37.25), (-37.25, -28.5), (-28.5, -19.75), (-19.75, -11)]
    SLOTS_E = [(11, 19.75), (19.75, 28.5)]
    # (slot, side, open/gated, stock, accent, floor, sign colour)
    SHOPS = [
        (SLOTS_W[0], +1, "open", "clothes", "mauve", "carpet_mauve", (1.0, 0.25, 0.3)),      # the clothing store: the dream starts outside it
        (SLOTS_W[1], +1, "gated", "books", "butter", "carpet_blue", (0.3, 0.6, 1.0)),
        (SLOTS_W[2], +1, "open", "candles", "peach", "floor_tile", (1.0, 0.6, 0.2)),        # smells of cinnamon
        (SLOTS_W[3], +1, "gated", "records", "sky", "carpet_grey", (1.0, 0.9, 0.3)),
        (SLOTS_W[0], -1, "gated", "boxes", "sage", "floor_tile", (0.3, 0.9, 0.6)),
        (SLOTS_W[1], -1, "open", "books", "plum", "carpet_blue", (0.8, 0.5, 1.0)),
        (SLOTS_W[2], -1, "gated", "clothes", "brick", "carpet_mauve", (1.0, 0.4, 0.6)),
        (SLOTS_W[3], -1, "open", "boxes", "teal", "floor_tile", (0.2, 0.9, 0.9)),
        (SLOTS_E[0], +1, "gated", "clothes", "plum", "carpet_mauve", (1.0, 0.5, 0.8)),
        (SLOTS_E[1], +1, "gated", "boxes", "sage", "floor_tile", (0.4, 1.0, 0.5)),
        (SLOTS_E[0], -1, "open", "boxes", "butter", "carpet_blue", (1.0, 0.8, 0.3)),
        (SLOTS_E[1], -1, "gated", "candles", "peach", "floor_tile", (1.0, 0.45, 0.2)),
    ]

    def acc_at(slot, side):
        for (s, sd, kind, stock, accent, floor, c) in SHOPS:
            if s == slot and sd == side:
                return "acc_" + accent
        return "wall"

    # ---- concourse arms -------------------------------------------------------
    arms = {}
    for name, (xa, xb) in (("cw", (-46, -11)), ("ce", (11, 28.5))):
        z = Zone(name, atlas="A", cluster="mall")
        arms[name] = z
        e = T / 2
        room(xa, -5, xb, 5, H_CON, None)
        baked.rect_up(xa - e, -5 - e, xb + e, -1.2, 0, "floor_tile")
        baked.rect_up(xa - e, -1.2, xb + e, 1.2, 0, "floor_band")
        baked.rect_up(xa - e, 1.2, xb + e, 5 + e, 0, "floor_tile")
        panels(xa + 0.6, -3.66, xb - 0.6, 3.66, H_CON, sx=4.4, sy=2.44)
        for side in (+1, -1):      # painted band along the bulkhead above the shop fronts
            f = 5 * side - side * (T / 2)
            props.box(xa, min(f, f - side * 0.02), GAP_H + 1.28, xb, max(f, f - side * 0.02), GAP_H + 1.44, "trim" if side > 0 else "trim_warm")
        z.set_probe((xa + xb) / 2, 0, 1.6, box=(xa, -5, 0, xb, 5, H_CON))
    arms["cw"].use()
    for x in (-37.5, -20.0):
        bench(x, 2.5); bench(x, -2.5)
        planter(x + 3.2, 0.0, 0.62)
    bin_(-31.0, 3.6); bin_(-14.5, -3.6)
    # the west end: glass doors with nothing but white light outside them
    wall_y(-46, -14, 14, mats=("wall_ext", "wall"), gaps=[(-3, 3, 2.7)])
    glass_doors(-46, -3, 3, facing=+1)
    sign(-46 + T / 2, 0, 3.25, 1.2, 0.3, "e", (0.25, 1.0, 0.45), glow=3.0, kind="exit")
    arms["ce"].use()
    bench(19.5, 2.5); bench(19.5, -2.5); planter(23.0, 0.0, 0.62); bin_(14.0, 3.6)

    # ---- shops ------------------------------------------------------------------
    front_gaps = {(+1, -1): [], (+1, 1): [], (-1, -1): [], (-1, 1): []}
    shop_zone = {-1: Zone("shops_w", atlas="A", cluster="mall"), 1: Zone("shops_e", atlas="A", cluster="mall")}
    for (xa, xb), side, state, stock, accent, floor, scol in SHOPS:
        arm = -1 if xa < 0 else 1
        z = shop_zone[arm].use()
        cx = (xa + xb) / 2
        yf, yb = 5 * side, 14 * side
        front_gaps[(side, arm)].append((cx - 3, cx + 3, GAP_H))
        room(xa, min(yf, yb), xb, max(yf, yb), H_STORE, floor)
        panels(xa + 0.6, min(yf, yb) + 0.9, xb - 0.6, max(yf, yb) - 0.9, H_STORE, sx=2.9, sy=2.44,
               m="light_cool" if state == "gated" else "light_panel")
        acc = "acc_" + accent
        first, last = xa in (-46, 11), xb in (-11, 28.5)
        wall_x(yb, xa, xb, mats=(acc, "wall_ext") if side > 0 else ("wall_ext", acc), ext=(first, last))
        fit_out(xa, xb, yf, yb, side, stock, accent)
        (arms["cw"] if arm < 0 else arms["ce"]).use()
        sign(cx, yf - side * (T / 2 + 0.075), GAP_H + 0.67, 4.6, 0.7, "s" if side > 0 else "n", scol)
        shopfront_trim(cx, yf, side, gated=(state == "gated"))
        if (xa, side) == (-46, +1):
            info["start_sign"] = len(Zone.cur.signs) - 1
    shop_zone[-1].use().set_probe(-41.6, 9.5, 1.6)
    shop_zone[1].use().set_probe(15.4, -9.5, 1.6)

    for side in (+1, -1):
        for arm, name, (xa, xb) in ((-1, "cw", (-46, -11)), (1, "ce", (11, 28.5))):
            arms[name].use()
            wall_x(5 * side, xa, xb, gaps=front_gaps[(side, arm)], ext=(False, False))
    # dividers between shops
    for side in (+1, -1):
        y0, y1 = (5, 14) if side > 0 else (-14, -5)
        shop_zone[-1].use()
        for i in range(1, 4):
            wall_y(SLOTS_W[i][0], y0, y1, mats=(acc_at(SLOTS_W[i - 1], side), acc_at(SLOTS_W[i], side)), ext=(False, False))
        shop_zone[1].use()
        wall_y(SLOTS_E[1][0], y0, y1, mats=(acc_at(SLOTS_E[0], side), acc_at(SLOTS_E[1], side)), ext=(False, False))
        wall_y(28.5, y0 if side < 0 else 8, y1 if side > 0 else -8, mats=(acc_at(SLOTS_E[1], side), "wall_ext"), ext=(side < 0, side > 0))

    # ---- the arcade, shut, all its machines on -------------------------------------
    z = Zone("arcade", atlas="A", cluster="mall", density=0.6)
    A = "wall_arcade"
    room(28.5, -8, 42, 8, 3.4, "carpet_arcade", ceil="ceiling_dark")
    wall_y(28.5, -8, 8, mats=("wall", A), gaps=[(-3, 3, GAP_H)])
    wall_y(42, -8, 8, mats=(A, "wall_ext"))
    wall_x(8, 28.5, 42, mats=(A, "wall_ext"), ext=(False, False))
    wall_x(-8, 28.5, 42, mats=("wall_ext", A), ext=(False, False))
    for k, y in enumerate((-5.4, -1.8, 1.8, 5.4)):
        emit.box(30.0, y - 0.04, 3.3, 40.5, y + 0.04, 3.38, "neon_arc_a" if k % 2 else "neon_arc_b", skip="z+")
    for x in np.arange(30.5, 41.2, 1.5):
        cabinet(float(x), 8 - T / 2 - 0.42, "s")
        cabinet(float(x), -8 + T / 2 + 0.42, "n")
    for y in np.arange(-5.5, 6, 1.3):
        if abs(y) > 0.5:
            cabinet(42 - T / 2 - 0.42, float(y), "w")
    for x in np.arange(33, 39, 1.5):
        cabinet(float(x), 0.45, "s"); cabinet(float(x), -0.45, "n")
    z.set_probe(0, 0, 0, share="ce")
    arms["ce"].use()
    sign(28.5 - T / 2 - 0.075, 0, GAP_H + 0.67, 4.6, 0.7, "w", (0.8, 0.3, 1.0))
    f = 28.5 - T / 2 - 0.01
    props.box(f - 0.07, -2.5, GAP_H + 0.22, f, 2.5, GAP_H + 1.12, "dark")
    for sy in (-3, 3):
        props.box(f - 0.04, sy - 0.05, 0, f, sy + 0.05, GAP_H, "metal", skip="z-")
    gates.poly([(28.5 - 0.04, 3, 0), (28.5 - 0.04, -3, 0), (28.5 - 0.04, -3, GAP_H), (28.5 - 0.04, 3, GAP_H)], "gate", two_sided=True)
    collide(28.4, -3, 28.6, 3)
    # the walls closing the east arm's corners
    wall_y(28.5, 5, 8, mats=("wall", "wall_ext"), ext=(False, False))
    wall_y(28.5, -8, -5, mats=("wall", "wall_ext"), ext=(False, False))

    # ---- centre court with the fountain ------------------------------------------
    z = Zone("court", atlas="A", cluster="mall")
    room(-11, -11, 11, 11, H_COURT, "floor_terrazzo", hole=(-4, -4, 4, 4))
    CT = H_COURT + 0.4
    wall_y(-11, -11, 11, gaps=[(-5, 5, H_CON)], top=CT)
    wall_y(11, -11, 11, gaps=[(-5, 5, H_CON)], top=CT)
    wall_x(11, -11, 11, gaps=[(-6, 6, H_CON)], top=CT, ext=(False, False))
    wall_x(-11, -11, 11, top=CT, ext=(False, False))
    for x, a_w, a_e in ((-11, acc_at(SLOTS_W[3], +1), "wall_ext"), (11, "wall_ext", acc_at(SLOTS_E[0], +1))):
        wall_y(x, 11, 14, mats=(a_w, a_e), ext=(True, True))
    for x, a_w, a_e in ((-11, acc_at(SLOTS_W[3], -1), "wall_ext"), (11, "wall_ext", acc_at(SLOTS_E[0], -1))):
        wall_y(x, -14, -11, mats=(a_w, a_e), ext=(True, True))
    for k in range(-4, 5, 2):       # skylight frame: throws a grid of shadow
        props.box(k - 0.06, -4, H_COURT - 0.05, k + 0.06, 4, H_COURT + 0.25, "white")
        props.box(-4, k - 0.06, H_COURT - 0.05, 4, k + 0.06, H_COURT + 0.25, "white")
    glass.rect_down(-4, -4, 4, 4, H_COURT + 0.1, "glass")
    for (x0, y0, x1, y1) in ((-11 + T / 2, -11 + T / 2, 11 - T / 2, -11 + T / 2 + 0.03), (-11 + T / 2, 11 - T / 2 - 0.03, 11 - T / 2, 11 - T / 2),
                             (-11 + T / 2, -11 + T / 2, -11 + T / 2 + 0.03, 11 - T / 2), (11 - T / 2 - 0.03, -11 + T / 2, 11 - T / 2, 11 - T / 2)):
        props.box(x0, y0, H_CON + 0.5, x1, y1, H_CON + 0.75, "trim")
    for (px, py) in ((-7.5, -7.5), (7.5, -7.5), (-7.5, 7.5), (7.5, 7.5), (0, -7.5), (0, 7.5), (-7.5, 0), (7.5, 0)):
        troffer(px, py, H_COURT, 1.2, 1.2)
    fountain()
    for (px, py) in ((-8.8, -8.8), (8.8, -8.8), (-8.8, 8.8), (8.8, 8.8)):
        planter(px, py, 0.8, tall=True)
    bench(-6.2, 0, "y"); bench(6.2, 0, "y"); bench(0, 6.2, "x")
    z.set_probe(0, -5.5, 1.6, box=(-11, -11, 0, 11, 11, H_COURT))
    # the glass lift stands against the south wall, doors facing the fountain
    info["lift"] = {"p": z.P(0, -9.4), "yaw": 0.0}
    info["fountain"] = {"p": z.P(0, 0), "r": 2.8, "y": 0.43}
    collide(-1.45, -10.85, -1.25, -7.95); collide(1.25, -10.85, 1.45, -7.95)      # its side glass
    info["lift_door"] = z.R([-1.25, -8.1, 1.25, -7.95])
    sign(0, -11 + T / 2 + 0.02, 3.4, 1.6, 0.4, "n", (0.9, 0.8, 0.5), glow=2.0, kind="small")

    # ---- food court (north) --------------------------------------------------------
    z = Zone("food", atlas="A", cluster="mall")
    room(-6, 11, 6, 15, H_CON, "floor_terrazzo")           # the neck
    wall_y(-6, 11, 15, ext=(False, False)); wall_y(6, 11, 15, ext=(False, False))
    panels(-4, 11.5, 4, 14.5, H_CON, sx=4, sy=3)
    room(-13, 15, 13, 39, H_CON, "floor_check")
    wall_x(15, -13, 13, gaps=[(-6, 6, H_CON)])
    wall_x(39, -13, 13, mats=("acc_cream", "wall_ext"))
    wall_y(-13, 15, 39, mats=("wall_ext", "wall"), ext=(False, False))
    wall_y(13, 15, 39, mats=("wall", "wall_ext"), ext=(False, False))
    panels(-11.6, 16, 11.6, 34.3, H_CON, sx=4.6, sy=3.66)
    stall_cols = [(1.0, 0.3, 0.2), (1.0, 0.8, 0.2), (0.3, 0.9, 0.5), (0.4, 0.6, 1.0), (1.0, 0.4, 0.8)]
    for i in range(5):
        x0 = -12.5 + i * 5.0
        baked.box(x0 + 0.3, 35.6, 0, x0 + 4.7, 36.4, 1.05, "counter", skip="z-", mats={"z+": "metal", "y-": "trim_warm" if i % 2 else "trim"}, solid=True)
        baked.box(x0 + 0.3, 35.5, 2.35, x0 + 4.7, 35.7, 3.3, "dark")            # menu board housing
        sign(x0 + 2.5, 35.5, 2.82, 4.0, 0.75, "s", (1.0, 0.92, 0.75), glow=5.0, kind="menu")
        emit.box(x0 + 0.6, 35.9, 1.75, x0 + 4.4, 36.1, 1.8, "heat_lamp", skip="z+")   # heat lamps
        props.box(x0 + 0.55, 35.85, 1.8, x0 + 4.45, 36.15, 1.86, "metal")
        for sx in (0.6, 4.4):
            props.box(x0 + sx - 0.02, 35.98, 1.05, x0 + sx + 0.02, 36.02, 1.8, "metal")
        if i:
            baked.box(x0 - 0.08, 35.6, 0, x0 + 0.08, 39 - T / 2, 3.3, "wall", skip="z-y+", solid=True)
        sign(x0 + 2.5, 35.48, 3.78, 3.6, 0.6, "s", stall_cols[i])
        for k in range(4):          # trays of food under the lamps
            props.box(x0 + 0.9 + k * 0.9, 35.8, 1.05, x0 + 1.5 + k * 0.9, 36.2, 1.10, "metal", skip="z-")
            props.box(x0 + 0.93 + k * 0.9, 35.83, 1.10, x0 + 1.47 + k * 0.9, 36.17, 1.13, "cloth_%d" % ((k + i) % 4 + (4 if k % 2 else 0)), skip="z-")
        # the kitchen behind
        baked.box(x0 + 0.5, 38.3, 0, x0 + 4.5, 39 - T / 2, 0.9, "metal", skip="z-y+")
        emit.rect_down(x0 + 1.5, 37.2, x0 + 3.5, 37.6, 3.28, "light_cool")
        if i in (0, 2, 3):
            person("idle", ("woman_a", "man_a", "woman_b")[i % 3], x0 + 2.4 + (i - 2) * 0.3, 37.0, -math.pi / 2, staff=1)
    baked.box(-12.5, 35.5, 3.3, 12.5, 35.9, H_CON, "trim", skip="z+")
    baked.rect_down(-12.85, 35.9, 12.85, 39 - T / 2, 3.3, "ceiling_plain")
    FAMILY_TABLE = (-4.5, 28.5)
    diners = {(4.5, 24.0): [("man_b", "eat", 0), ("woman_b", "sit", 2)], (0.0, 19.5): [("woman_a", "eat", 1)], (9.0, 28.5): [("man_a", "sit", 3)]}
    for i, tx in enumerate((-9, -4.5, 0, 4.5, 9)):
        for j, ty in enumerate((19.5, 24, 28.5, 32.5)):
            if (i + j) % 2 == 1 and j in (0, 3):
                continue
            seats = table_set(tx, ty)
            if (tx, ty) == FAMILY_TABLE:
                fam = []
                for (who, clip), (sx_, sy_, a) in zip((("man_a", "eat"), ("girl", "eat"), ("woman_a", "eat"), ("boy", "eat")), seats):
                    fam.append(person("eat", who, sx_, sy_, a, family=1))
                # their meal
                for a in range(4):
                    px, py = tx + math.cos(a * math.pi / 2) * 0.3, ty + math.sin(a * math.pi / 2) * 0.3
                    props.box(px - 0.13, py - 0.1, 0.74, px + 0.13, py + 0.1, 0.752, "seat_plastic", skip="z-")
                    props.cyl(px + 0.05, py, 0.752, 0.85, 0.035, "paper", segs=8)
            for (who, clip, seat) in diners.get((tx, ty), []):
                sx_, sy_, a = seats[seat]
                person(clip, who, sx_, sy_, a)
    for px in (-11.8, 11.8):
        planter(px, 16.6, 0.7, tall=True)
        bin_(px, 22.0)
    z.meta["familyTable"] = z.P(*FAMILY_TABLE)
    z.set_probe(0, 26, 1.6, box=(-13, 15, 0, 13, 39, H_CON))

    # ---- people who are only there to walk past you ---------------------------------
    arms["cw"].use()
    person("walk", "woman_a", path=[(-43, -3.3), (-13.5, -3.3)])
    person("walk", "man_b", path=[(-14, 3.4), (-30, 3.4), (-30, 2.6), (-14, 2.6)])
    person("sit", "man_a", -20.0, 2.5, math.pi / 2 * 3, bench=1)
    shop_zone[-1].use()
    person("browse", "woman_b", -43.9, 12.9, math.pi / 2)            # in the clothing store, at the back wall
    person("walk", "man_a", path=[(-39.4, 7.0), (-39.4, 12.4)], pause=4.0)
    person("browse", "man_b", -24.2, 12.9, math.pi / 2)             # candles
    person("browse", "woman_a", -33.0, -12.9, -math.pi / 2)          # books
    person("browse", "girl", -31.2, -12.9, -math.pi / 2)
    person("walk", "woman_b", path=[(-17.6, -7.0), (-13.4, -7.0), (-13.4, -12.2), (-17.6, -12.2)], pause=3.0)
    shop_zone[1].use()
    person("browse", "man_a", 13.2, -12.9, -math.pi / 2)
    arms["ce"].use()
    person("walk", "woman_b", path=[(13, 3.2), (26.5, 3.2)])
    z = [zz for zz in Zone.all if zz.name == "food"][0].use()
    person("walk", "man_a", path=[(-5, 17.2), (5, 17.2), (5, 21.8), (-5, 21.8)])

    info["spawn"] = arms["cw"].P(-41.6, 1.4) + [round(0.0 - math.pi / 2, 4)]      # outside the clothing store, looking down the concourse
    info["candles"] = arms["cw"].R([-28.5, 5, -19.75, 14])
    return info
