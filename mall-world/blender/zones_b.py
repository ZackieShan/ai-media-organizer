"""After the food court: the glass lift, the hall that does not end, the escalator
that gets steeper, and the level it lets you off on (windows on the sea, the cinema,
the department store, the break room, the staff hallway)."""
from lib import *      # noqa: F401,F403
import materials       # noqa: F401
from zones_a import person, yaw3, island

SHORE = (0.0, -600.0)      # where the beach cluster sits in the Blender scene (the building's sea face is y = 0)
UP_Z = 14.0                # the upper level is the top of that building
HALL_H = 4.4


def shell(x0, y0, z0, x1, y1, z1, t=0.3, open_=""):
    """Bake-only dark box round something that is lit only from inside."""
    for k, b in (("z-", (x0, y0, z0 - t, x1, y1, z0)), ("z+", (x0, y0, z1, x1, y1, z1 + t)), ("x-", (x0 - t, y0, z0, x0, y1, z1)),
                 ("x+", (x1, y0, z0, x1 + t, y1, z1)), ("y-", (x0, y0 - t, z0, x1, y0, z1)), ("y+", (x0, y1, z0, x1, y1 + t, z1))):
        if k not in open_:
            blockers.box(*b, "dark")


# ------------------------------------------------------------------ the glass lift
def build_lift():
    z = Zone("lift", atlas="B", kind="object", bake_at=(200, 0, 0), density=2.2, cluster="lift")
    W, D, H = 1.25, 1.45, 2.6
    baked.rect_up(-W, -D, W, D, 0, "carpet_red")
    baked.rect_down(-W, -D, W, D, H, "ceiling_plain")
    emit.rect_down(-0.75, -0.75, 0.75, 0.75, H - 0.012, "light_warm")
    for sx in (-1, 1):
        for sy in (-1, 1):
            props.box(sx * W - 0.05, sy * D - 0.05, 0, sx * W + 0.05, sy * D + 0.05, H, "chrome", skip="z-z+")
    # brushed skirt and a rail on the three glass sides
    props.box(-W, -D - 0.03, 0, W, -D + 0.03, 0.42, "metal", skip="z-")
    props.box(-W, -D + 0.06, 0.9, W, -D + 0.11, 0.95, "chrome")
    glass.poly([(-W, -D, 0.42), (W, -D, 0.42), (W, -D, H), (-W, -D, H)], "glass", two_sided=True)
    for sx in (-1, 1):
        props.box(sx * W - 0.03, -D, 0, sx * W + 0.03, D, 0.42, "metal", skip="z-")
        props.box(sx * (W - 0.11), -D, 0.9, sx * (W - 0.06), D, 0.95, "chrome")
        glass.poly([(sx * W, -D, 0.42), (sx * W, D, 0.42), (sx * W, D, H), (sx * W, -D, H)], "glass", two_sided=True)
    # front: two fixed panels, a header, the opening between them
    for sx in (-1, 1):
        props.box(min(sx * 0.56, sx * W), D - 0.04, 0, max(sx * 0.56, sx * W), D + 0.04, H, "metal", skip="z-z+")
    props.box(-0.56, D - 0.04, 2.1, 0.56, D + 0.04, H, "metal", skip="z+")
    props.box(-0.2, D - 0.06, 2.22, 0.2, D - 0.04, 2.36, "dark")
    emit.box(-0.12, D - 0.065, 2.26, 0.12, D - 0.06, 2.32, "neon_yellow", skip="y+z-z+x-x+")
    # the buttons: a tall plate, far too many floors
    props.box(0.68, D - 0.07, 0.85, 1.02, D - 0.04, 1.75, "metal_dark")
    for r in range(9):
        for c in range(3):
            bx, bz = 0.75 + c * 0.1, 0.93 + r * 0.085
            emit.box(bx, D - 0.078, bz, bx + 0.05, D - 0.07, bz + 0.05, "light_warm" if (r, c) != (0, 1) else "neon_pink", skip="y+z-z+x-x+")
    collide(-W - 0.12, -D, -W, D); collide(W, -D, W + 0.12, D); collide(-W, -D - 0.12, W, -D)
    collide(-W, D - 0.02, -0.56, D + 0.12); collide(0.56, D - 0.02, W, D + 0.12)
    shell(-3, -3, -0.2, 3, 3, 3.4)
    z.set_probe(0, 0, 1.5)
    for nm, x0, x1 in (("lift_door_l", -0.56, 0.0), ("lift_door_r", 0.0, 0.56)):
        g = Geo(nm)
        g.box(x0, D - 0.025, 0.02, x1, D + 0.025, 2.1, "chrome")
        g.box(x0 + 0.13, D - 0.03, 0.9, x1 - 0.13, D + 0.03, 1.9, "glass_dark")
        extra(g)
    return {"half": [W, D], "h": H, "door": 0.56, "panel": z.P(0.85, D - 0.1, 1.3)}


# ------------------------------------------------------------------ the hall that does not end
def build_hall():
    H = HALL_H
    REP = 3
    BAKE_Y = 300.0
    z = Zone("hall", atlas="B", kind="cell", period=(0.0, 20.0), repeat=REP, bake_at=(0, BAKE_Y, 0), density=1.5, cluster="hall")
    baked.rect_up(-4, -10, -1, 10, 0, "floor_tile"); baked.rect_up(-1, -10, 1, 10, 0, "floor_band"); baked.rect_up(1, -10, 4, 10, 0, "floor_tile")
    baked.rect_down(-4, -10, 4, 10, H, "ceiling")
    blockers.box(-9.2, -10, H + 0.02, 9.2, 10, H + 0.4, "dark")
    stock = ["clothes", "books", "boxes", "candles", "records", "boxes", "clothes", "books"]
    accent = ["mauve", "butter", "sage", "peach", "sky", "plum", "teal", "brick"]
    floors = ["carpet_mauve", "carpet_blue", "floor_tile", "floor_tile", "carpet_grey", "carpet_blue", "carpet_mauve", "floor_tile"]
    colors = [(1.0, 0.3, 0.4), (0.3, 0.6, 1.0), (0.4, 1.0, 0.6), (1.0, 0.6, 0.2), (1.0, 0.9, 0.3), (0.8, 0.5, 1.0), (0.2, 0.9, 0.9), (1.0, 0.45, 0.25)]
    k = 0
    for side in (-1, 1):
        xf, xb = side * 4.0, side * 8.6
        xa, xc = min(xf, xb), max(xf, xb)
        wall_y(xf, -10, 10, gaps=[(-10 + 5 * i + 0.3, -5 + 5 * i - 0.3, 3.0) for i in range(4)], top=H + 0.4, ext=(False, False))
        wall_y(xb, -10, 10, top=3.5, ext=(False, False))
        for i in range(4):
            ya, yb = -10 + 5 * i, -5 + 5 * i
            yc = ya + 2.5
            am = "acc_" + accent[k]
            wall_x(ya, xa + 0.15, xc - 0.15, mats=(am, am), top=3.5, ext=(False, False))
            baked.rect_up(xa, ya, xc, yb, 0, floors[k])
            baked.rect_down(xa, ya, xc, yb, 3.4, "ceiling")
            troffer(side * 6.3, yc, 3.4, along="y")
            shelves_y(ya + 0.3, yb - 0.3, xb - side * T / 2, -side, m="shelf_" + stock[k])
            if stock[k] == "clothes":
                rack(side * 6.0, yc, "y")
            else:
                island(side * 6.2 - 0.3, yc - 1.4, side * 6.2 + 0.3, yc + 1.4, "shelf_" + stock[k])
            gates.poly([(xf, ya + 0.3, 0), (xf, yb - 0.3, 0), (xf, yb - 0.3, 3.0), (xf, ya + 0.3, 3.0)], "gate", two_sided=True)
            collide(xf - 0.15, ya, xf + 0.15, yb)
            fa = xf - side * T / 2
            props.box(min(fa, fa - side * 0.07), yc - 1.8, 3.28, max(fa, fa - side * 0.07), yc + 1.8, 4.02, "dark")
            props.box(min(fa, fa - side * 0.04), ya + 0.3, 2.9, max(fa, fa - side * 0.04), yb - 0.3, 3.0, "metal_dark")
            sign(fa - side * 0.085, yc, 3.65, 3.3, 0.6, "e" if side < 0 else "w", colors[k], glow=3.0)
            k += 1
    for yy in (-7.5, -2.5, 2.5, 7.5):
        for xx in (-2.2, 2.2):
            troffer(xx, yy, H)
    bench(0.0, -6.0, "y"); planter(0.0, 4.0, 0.62); bin_(-3.4, 0.6)
    z.set_probe(0, 0, 1.6, box=(-4, -40, 0, 4, 40, H))

    # the end it starts from: a wall, and the lift you came in
    cap = Zone("hall_cap", atlas="B", kind="object", bake_at=(0, BAKE_Y - (REP + 0.5) * 20 - 3.0, 0), cluster="hall")
    baked.rect_up(-4, 0.15, -1, 3, 0, "floor_tile"); baked.rect_up(-1, 0.15, 1, 3, 0, "floor_band"); baked.rect_up(1, 0.15, 4, 3, 0, "floor_tile")
    baked.rect_down(-4, 0.15, 4, 3, H, "ceiling")
    wall_x(0, -4, 4, gaps=[(-0.6, 0.6, 2.15)], top=H + 0.4)
    wall_y(-4, 0.15, 3, top=H + 0.4, ext=(False, False)); wall_y(4, 0.15, 3, top=H + 0.4, ext=(False, False))
    for sx in (-1, 1):
        props.box(sx * 0.6 - 0.05, 0.13, 0, sx * 0.6 + 0.05, 0.19, 2.2, "chrome", skip="z-")
        planter(sx * 3.0, 1.2, 0.6)
    props.box(-0.65, 0.13, 2.15, 0.65, 0.19, 2.25, "chrome")
    props.box(0.95, 0.15, 1.0, 1.1, 0.17, 1.25, "metal_dark"); emit.box(1.0, 0.17, 1.1, 1.05, 0.175, 1.15, "neon_yellow", skip="y-z-z+x-x+")
    troffer(0, 1.6, H)
    sign(0, 0.15 + 0.02, 2.75, 1.5, 0.34, "n", (0.9, 0.8, 0.5), glow=1.5, kind="small")
    blockers.box(-2, -3.6, -0.2, 2, -0.17, 3.2, "dark")
    blockers.box(-4.4, -0.3, H + 0.02, 4.4, 3, H + 0.4, "dark")
    far = 3 + (2 * REP + 1) * 20
    blockers.box(-9.5, far, -0.5, 9.5, far + 0.4, 7, "dark")
    cap.set_probe(0, 0, 0, share="hall")
    return {"start": 3.0, "period": 20.0, "car": cap.P(0, -1.65), "h": H}


# ------------------------------------------------------------------ the escalator
def esc_path():
    """[(y, z, slope)] every metre or so of travel: it starts like any escalator and ends nearly a ladder."""
    Lh, y0 = 30.0, 1.6
    f = lambda t: 0.5 * t + 0.8 * t ** 3 / (Lh * Lh)
    df = lambda t: 0.5 + 2.4 * t * t / (Lh * Lh)
    pts = [(0.15, 0.0, 0.0), (y0, 0.0, 0.0)]
    t, acc = 0.0, 0.0
    while t < Lh:
        dt = 0.02
        acc += dt * math.sqrt(1 + df(t) ** 2)
        t += dt
        if acc >= 1.0:
            acc = 0.0
            pts.append((y0 + t, f(t), df(t)))
    pts.append((y0 + Lh, f(Lh), df(Lh)))
    top = f(Lh)
    pts.append((y0 + Lh + 0.01, top, 0.0))
    pts.append((y0 + Lh + 2.6, top, 0.0))
    return pts


def build_escalator():
    z = Zone("esc", atlas="B", kind="object", bake_at=(300, 300, 0), density=0.45, cluster="esc")
    P = esc_path()
    clear = lambda s: 3.1 * math.sqrt(1 + s * s) ** 0.9
    wall_x(0, -4, 4, gaps=[(-1.5, 1.5, 3.5)], top=HALL_H + 0.4, ext=(False, False))
    for i, (a, b) in enumerate(zip(P[:-1], P[1:])):
        (ya, za, sa), (yb, zb, sb) = a, b
        if yb - ya < 1e-3 and abs(zb - za) < 1e-3:
            continue
        ca, cb = clear(sa), clear(sb)

        def strip(x0, x1, d0, d1, m, flip=False):
            q = [(x0, ya, za + d0), (x1, ya, za + d1), (x1, yb, zb + d1), (x0, yb, zb + d0)]
            baked.poly(q[::-1] if flip else q, m)
        strip(-1.5, 1.5, -0.35, -0.35, "metal_dark")
        strip(0.55, 0.55, 0.0, 0.95, "metal"); strip(-0.55, -0.55, 0.0, 0.95, "metal", flip=True)
        strip(0.55, 0.8, 0.95, 0.95, "rubber"); strip(-0.8, -0.55, 0.95, 0.95, "rubber")
        strip(0.8, 0.8, 0.15, 0.95, "metal_dark", flip=True); strip(-0.8, -0.8, 0.15, 0.95, "metal_dark")
        strip(0.8, 1.5, 0.15, 0.15, "metal_dark"); strip(-1.5, -0.8, 0.15, 0.15, "metal_dark")
        baked.poly([(-1.5, ya, za - 0.35), (-1.5, ya, za + ca), (-1.5, yb, zb + cb), (-1.5, yb, zb - 0.35)][::-1], "wall")
        baked.poly([(1.5, ya, za - 0.35), (1.5, ya, za + ca), (1.5, yb, zb + cb), (1.5, yb, zb - 0.35)], "wall")
        baked.poly([(-1.5, ya, za + ca), (-1.5, yb, zb + cb), (1.5, yb, zb + cb), (1.5, ya, za + ca)], "ceiling_plain")
        if i % 5 == 2:
            e = 0.04
            emit.poly([(-0.6, ya, za + ca - e), (-0.6, yb, zb + cb - e), (0.6, yb, zb + cb - e), (0.6, ya, za + ca - e)], "light_panel")
    ye, zt = P[-1][0], P[-1][1]
    ct = clear(0.0)
    emit.poly([(-1.5, ye, zt), (1.5, ye, zt), (1.5, ye, zt + ct + 6), (-1.5, ye, zt + ct + 6)], "daylight_soft")
    # the hall it leaves from, as far as the bake is concerned
    ghost.rect_down(-3.5, -8, 3.5, -1.5, HALL_H, "light_dim")
    blockers.box(-4.6, -10.3, HALL_H + 0.05, 4.6, -0.16, HALL_H + 0.4, "dark")
    blockers.box(-4.6, -10.3, -0.3, 4.6, 0, -0.02, "dark")
    blockers.box(-4.6, -10.3, 0, -4.3, 0, HALL_H, "dark"); blockers.box(4.3, -10.3, 0, 4.6, 0, HALL_H, "dark")
    blockers.box(-4.6, -10.6, 0, 4.6, -10.3, HALL_H, "dark")
    z.set_probe(0, 9, 0.5 * 7.4 + 0.8 * 7.4 ** 3 / 900 + 1.6)
    return {"path": [[round(p[0], 3), round(p[1], 3)] for p in P[1:]], "half": 0.5, "top": [round(ye, 3), round(zt, 3)]}


# ------------------------------------------------------------------ the upper level
def gate_seats(x, y, n, facing, m="seat_vinyl"):
    """A row of n linked seats along Y at x, facing +x or -x (facing = +1 / -1). Returns seat (x, y, heading)."""
    w = 0.56
    out = []
    props.box(x - 0.04, y, 0.3, x + 0.04, y + n * w, 0.36, "metal_dark")
    for k in (0, n):
        props.box(x - 0.25, y + k * w - 0.03, 0, x + 0.25, y + k * w + 0.03, 0.04, "metal_dark")
        props.box(x - 0.03, y + k * w - 0.03, 0, x + 0.03, y + k * w + 0.03, 0.3, "metal_dark", skip="z-z+")
    for k in range(n):
        y0, y1 = y + k * w + 0.03, y + (k + 1) * w - 0.03
        props.box(x - 0.24, y0, 0.36, x + 0.24, y1, 0.44, m)
        xb = x - facing * 0.24
        props.poly([(xb, y0, 0.44), (xb, y1, 0.44), (xb - facing * 0.1, y1, 0.95), (xb - facing * 0.1, y0, 0.95)], m, two_sided=True)
        out.append((x + facing * 0.02, (y0 + y1) / 2, 0.0 if facing > 0 else math.pi))
    collide(x - 0.3, y, x + 0.3, y + n * w)
    return out


def build_upper():
    ox, oy = SHORE
    off = (ox, oy, UP_Z)
    info = {"floor": UP_Z}
    # ---- the lobby: a wall of windows, and the sea behind the mall --------------------------------
    z = Zone("up_lobby", atlas="C", off=off, cluster="upper")
    H = 5.0
    room(-14, 0.5, 14, 14.5, H, "carpet_blue")
    baked.box(-14, 0.35, 0, 14, 0.65, 0.35, "wall", skip="z-y-")
    baked.box(-14, 0.35, 4.5, 14, 0.65, H, "wall", skip="z+y-")
    glass.poly([(-14, 0.5, 0.35), (14, 0.5, 0.35), (14, 0.5, 4.5), (-14, 0.5, 4.5)], "glass", two_sided=True)
    for k in range(-14, 15, 2):
        props.box(k - 0.05, 0.42, 0.35, k + 0.05, 0.58, 4.5, "metal_dark", skip="z-z+")
    props.box(-14, 0.44, 2.55, 14, 0.56, 2.63, "metal_dark")
    collide(-14, 0.3, 14, 0.75)
    wall_y(-14, 0.5, 14.5, mats=("wall_dark", "wall"), gaps=[(7.5, 10.5, 3.2)], top=H + 0.4)
    wall_y(14, 0.5, 14.5, mats=("wall", "wall_black"), gaps=[(6, 9, 3.0)], top=H + 0.4)
    wall_x(14.5, -14, 14, mats=("wall", "wall_dept"), gaps=[(-5, 5, 3.4)], top=H + 0.4, ext=(False, False))
    # where you came up: the top of the escalator, and nothing you want to look down
    baked.rect_up(-16.6, 7.5, -14.15, 10.5, 0, "floor_tile")
    baked.poly([(-16.6, 7.5, 0), (-16.6, 10.5, 0), (-20, 10.5, -9), (-20, 7.5, -9)], "step")
    baked.box(-20.3, 7.2, -9.5, -14.15, 7.5, 3.4, "wall_dark", skip="z-z+y-")
    baked.box(-20.3, 10.5, -9.5, -14.15, 10.8, 3.4, "wall_dark", skip="z-z+y+")
    baked.box(-20.3, 7.5, -9.5, -20.0, 10.5, 3.4, "wall_black", skip="z-z+x-")
    baked.rect_down(-20, 7.5, -14.15, 10.5, 3.3, "ceiling_dark")
    blockers.box(-20.6, 6.9, 3.42, -14.2, 11.1, 3.8, "dark"); blockers.box(-20.6, 6.9, -10, -14.2, 11.1, -9.5, "dark")
    for yy in (7.55, 10.45):
        props.box(-16.6, yy - 0.05, 0, -14.3, yy + 0.05, 0.95, "metal", skip="z-")
        props.box(-16.6, yy - 0.07, 0.95, -14.3, yy + 0.07, 1.0, "rubber")
    collide(-14.75, 7.5, -14.45, 10.5)
    panels(-12, 3.5, 12, 13.5, H, sx=6, sy=5)
    bench(-6, 3.4, "x"); bench(6, 3.4, "x"); planter(-12.6, 2.0, 0.7, tall=True); planter(12.6, 2.0, 0.7, tall=True); bin_(13.2, 12.5)
    sign(14 - T / 2 - 0.02, 7.5, 3.9, 3.6, 0.8, "w", (1.0, 0.85, 0.4), glow=5.0)
    for k in range(10):
        emit.box(13.8, 5.75 + k * 0.39, 3.3, 13.845, 5.83 + k * 0.39, 3.38, "light_warm", skip="x+")
    sign(0, 14.5 - T / 2 - 0.02, 4.0, 5.4, 0.72, "s", (0.85, 0.9, 1.0), glow=3.0)
    z.set_probe(0, 7.5, 1.6, box=(-14, 0.5, 0, 14, 14.5, H))
    person("idle", "woman_b", -3.0, 1.9, -math.pi / 2); person("idle", "man_b", 5.2, 2.1, -math.pi / 2)
    sp = z.P(-11.6, 9.0)
    info["spawn"] = [sp[0], sp[1], sp[2], -1.5708]
    info["windows"] = z.R([-14, 0.5, 14, 5.0])

    # ---- the cinema: one film ----------------------------------------------------------------------
    z = Zone("cinema", atlas="C", off=off, cluster="upper", density=0.7)
    cur = "curtain"
    if fio_tex("curtain", "textures/curtains.png"):
        mat(cur, tex="curtain", tile=(5.0, 6.6), rough=0.9)
    else:
        mat(cur, (0.30, 0.03, 0.04), rough=0.9)
    AH = 6.5
    baked.rect_up(14.15, 6, 18 - 0.15, 9, 0, "carpet_red"); baked.rect_down(14.15, 6, 18 - 0.15, 9, 3.0, "ceiling_dark")
    wall_x(6, 14.15, 17.85, mats=("wall_ext", "wall_black"), top=3.3, ext=(False, False))
    wall_x(9, 14.15, 17.85, mats=("wall_black", "wall_ext"), top=3.3, ext=(False, False))
    blockers.box(14.15, 5.7, 3.02, 17.9, 9.3, 3.4, "dark")
    room(18, 0.8, 38, 14.2, AH, "carpet_red", ceil="ceiling_dark")
    wall_y(18, 0.8, 14.2, mats=("wall_black", "wall_black"), gaps=[(6, 9, 3.0)], top=AH + 0.4)
    wall_y(38, 0.8, 14.2, mats=("wall_black", "wall_ext"), top=AH + 0.4)
    wall_x(0.8, 18, 38, mats=("wall_ext", cur), top=AH + 0.4, ext=(False, False))
    wall_x(14.2, 18, 38, mats=(cur, "wall_ext"), top=AH + 0.4, ext=(False, False))
    xs = 38 - T / 2 - 0.02
    emit.poly([(xs, 12.5, 1.2), (xs, 2.5, 1.2), (xs, 2.5, 5.7), (xs, 12.5, 5.7)], "movie", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    props.box(xs - 0.03, 2.3, 1.0, xs + 0.01, 12.7, 1.2, "black"); props.box(xs - 0.03, 2.3, 5.7, xs + 0.01, 12.7, 5.9, "black")
    for r in range(9):
        x = 21.5 + r * 1.25
        for (y0, n) in ((2.0, 8), (8.2, 8)):
            for k in range(n):
                ya = y0 + k * 0.6
                props.box(x - 0.22, ya + 0.03, 0.2, x + 0.26, ya + 0.57, 0.46, "seat_red", skip="z-")
                props.poly([(x - 0.22, ya + 0.03, 0.46), (x - 0.22, ya + 0.57, 0.46), (x - 0.36, ya + 0.57, 1.05), (x - 0.36, ya + 0.03, 1.05)], "seat_red", two_sided=True)
            props.box(x - 0.24, y0 - 0.03, 0, x + 0.24, y0 + 0.03, 0.62, "dark", skip="z-")
            props.box(x - 0.24, y0 + n * 0.6 - 0.03, 0, x + 0.24, y0 + n * 0.6 + 0.03, 0.62, "dark", skip="z-")
            collide(x - 0.4, y0, x + 0.3, y0 + n * 0.6)
        emit.box(x - 0.05, 6.95, 0.02, x + 0.05, 7.0, 0.06, "light_dim", skip="z-")
    emit.box(18.2, 5.6, 2.5, 18.24, 5.95, 2.62, "exit_glow", skip="x-")
    z.set_probe(24, 7.5, 1.6, box=(18, 0.8, 0, 38, 14.2, AH))
    info["screen"] = {"p": z.P(xs - 0.02, 7.5, 3.45), "w": 10.0, "h": 4.5}
    info["cinema"] = z.R([18, 0.8, 38, 14.2])

    # ---- the department store: the shoppers never see you; the staff do ---------------------------
    z = Zone("dept", atlas="C", off=off, cluster="upper")
    DH = 4.2
    room(-22, 14.5, 22, 44.5, DH, "carpet_dept")
    wall_x(14.5, -22, -14.15, mats=("wall_ext", "wall_dept"), top=DH + 0.4, ext=(True, False))
    wall_x(14.5, 14.15, 22, mats=("wall_ext", "wall_dept"), top=DH + 0.4, ext=(False, True))
    wall_y(-22, 14.5, 44.5, mats=("wall_ext", "wall_dept"), top=DH + 0.4, ext=(False, False))
    wall_y(22, 14.5, 44.5, mats=("wall_dept", "wall_ext"), top=DH + 0.4, ext=(False, False))
    wall_x(44.5, -22, 22, mats=("wall_dept", "wall_staff"), gaps=[(9.0, 10.1, 2.15)], top=DH + 0.4)
    for cx in (-11, 0, 11):
        for cy in (22, 30, 38):
            if cx == 0 and cy == 22:
                continue
            baked.box(cx - 0.3, cy - 0.3, 0, cx + 0.3, cy + 0.3, DH, "wall_dept", skip="z-z+", solid=True)
            props.box(cx - 0.32, cy - 0.32, 0, cx + 0.32, cy + 0.32, 0.12, "trim")
    rnd = random.Random(7)
    for gx in (-18, -14.5, -7.5, -4, 4, 7.5, 14.5, 18):
        for gy in (19, 24.5, 30, 35.5, 41):
            if gx in (4, 7.5) and gy == 19:
                continue
            rack(gx, gy, "y" if rnd.random() < 0.5 else "x", L=1.8)
    shelves_y(16, 43, -22 + T / 2, +1, m="shelf_clothes"); shelves_y(16, 43, 22 - T / 2, -1, m="shelf_boxes")
    shelves_x(-20, 7.5, 44.5 - T / 2, -1, m="shelf_clothes")
    baked.box(4.6, 17.6, 0, 8.4, 18.5, 0.95, "counter", skip="z-", mats={"z+": "laminate"}, solid=True)
    props.box(5.2, 17.85, 0.95, 5.6, 18.25, 1.17, "metal_dark", skip="z-"); props.box(7.3, 17.85, 0.95, 7.7, 18.25, 1.17, "metal_dark", skip="z-")
    panels(-21, 15.5, 21, 43.5, DH, sx=5.25, sy=4.9)
    props.box(8.95, 44.33, 0, 9.0, 44.39, 2.2, "metal", skip="z-"); props.box(10.1, 44.33, 0, 10.15, 44.39, 2.2, "metal", skip="z-")
    sign(9.55, 44.5 - T / 2 - 0.02, 2.42, 0.9, 0.22, "s", (1.0, 0.35, 0.3), glow=1.5, kind="small")
    z.set_probe(0, 27, 1.6, box=(-22, 14.5, 0, 22, 44.5, DH))
    for (who, x, y, a) in (("woman_a", 3.2, 20.5, -1.6), ("man_a", -6.0, 27.0, 0.3), ("woman_b", 9.0, 33.0, -2.4), ("man_b", -2.0, 40.0, -1.2)):
        person("staff", who, x, y, a)
    for who, path in (("woman_b", [(-1.5, 17), (-1.5, 42), (-9.5, 42), (-9.5, 17)]), ("man_a", [(1.5, 42.6), (1.5, 21.7), (9.6, 21.7), (9.6, 42.6)]),
                      ("woman_a", [(-20, 21.7), (-12.5, 21.7), (-12.5, 38.3), (-20, 38.3)]), ("girl", [(16.3, 43), (16.3, 16.5), (12.6, 16.5), (12.6, 43)]),
                      ("man_b", [(-5.8, 16.6), (20, 16.6), (20, 27.2), (-5.8, 27.2)])):
        person("walk", who, path=path)
    for (who, x, y, a) in (("woman_a", -15.2, 30.0, 0.0), ("boy", 5.0, 30.0, math.pi), ("man_b", -17.0, 41.0, 0.0), ("woman_b", 17.2, 24.5, math.pi)):
        person("browse", who, x, y, a)
    hp = z.P(9.0, 44.5)
    info["dept"] = {"rect": z.R([-22, 14.5, 22, 44.5]), "entrance": z.P(0, 14.5), "back": {"hinge": [hp[0], hp[2]], "w": 1.1}}
    g = door_leaf("dept_back_door", 1.1, 2.15)
    extra(g)

    # ---- the break room: everyone at the table stands up ------------------------------------------
    z = Zone("breakroom", atlas="C", off=off, cluster="upper", density=1.3)
    BH = 2.7
    room(6, 44.5, 13, 50.5, BH, "floor_vct")
    wall_y(13, 44.5, 50.5, mats=("wall_staff", "wall_ext"), top=BH + 0.3, ext=(False, True))
    wall_x(50.5, 6, 13, mats=("wall_staff", "wall_ext"), top=BH + 0.3, ext=(True, False))
    wall_y(6, 44.5, 50.5, mats=("blocks", "wall_staff"), gaps=[(47.0, 48.0, 2.1)], top=BH + 0.3, ext=(False, False))
    tx, ty = 9.6, 47.6
    if not model("Retro_Simple_Dining_Table", tx, ty, 0, solid=True):
        props.box(tx - 1.05, ty - 0.7, 0.72, tx + 1.05, ty + 0.7, 0.78, "laminate"); collide(tx - 1.05, ty - 0.7, tx + 1.05, ty + 0.7)
        for sx in (-1, 1):
            for sy in (-1, 1):
                props.box(tx + sx * 0.95 - 0.03, ty + sy * 0.6 - 0.03, 0, tx + sx * 0.95 + 0.03, ty + sy * 0.6 + 0.03, 0.72, "metal", skip="z-z+")
    who = ["man_a", "woman_a", "man_b", "woman_b", "man_a"]
    k = 0
    for (cx, cy, a) in ((tx - 0.65, ty - 1.05, math.pi / 2), (tx + 0.65, ty - 1.05, math.pi / 2), (tx - 0.65, ty + 1.05, -math.pi / 2),
                        (tx + 0.65, ty + 1.05, -math.pi / 2), (tx + 1.45, ty, math.pi), (tx - 1.45, ty, 0.0)):
        chair(cx, cy, a)
        if k < 5:
            person("sit", who[k], cx, cy, a, table=1)
        k += 1
    for j in range(4):
        props.cyl(tx - 0.6 + j * 0.4, ty + (0.15 if j % 2 else -0.2), 0.79, 0.88, 0.04, "paper", segs=8)
    baked.box(6.3, 49.75, 0, 10.6, 50.35, 0.9, "counter", skip="z-y+", mats={"z+": "laminate"}, solid=True)
    props.box(7.0, 49.85, 0.9, 7.5, 50.25, 1.2, "white"); props.box(8.6, 49.9, 0.9, 9.0, 50.2, 1.18, "metal_dark")
    props.box(12.15, 49.6, 0, 12.85, 50.3, 1.78, "white", skip="z-"); collide(12.15, 49.6, 12.85, 50.3)
    props.box(12.2, 45.1, 0, 12.85, 46.1, 1.85, "metal_dark", skip="z-"); collide(12.2, 45.1, 12.85, 46.1)
    emit.poly([(12.19, 46.0, 0.5), (12.19, 45.2, 0.5), (12.19, 45.2, 1.75), (12.19, 46.0, 1.75)], "vend_glow")
    model("1970s/Wall_Clock_70s", 11.0, 50.35, 2.0, s=1.3)
    model("1970s/Water_Cooler_70s", 6.55, 45.2, 0, a=-math.pi / 2, solid=True)
    troffer(8.0, 47.5, BH, m="light_cool"); troffer(11.2, 47.5, BH, m="light_cool")
    z.set_probe(9.6, 46.0, 1.5, box=(6, 44.5, 0, 13, 50.5, BH))
    info["breakroom"] = {"rect": z.R([6.15, 44.65, 12.85, 50.35]), "table": z.P(tx, ty)}

    # ---- the staff hallway: a voice through the wall ----------------------------------------------
    z = Zone("staffhall", atlas="C", off=off, cluster="upper")
    SH = 2.6
    room(-30, 46.5, 5.85, 48.5, SH, "floor_vct_green", ceil="ceiling_plain")
    wall_x(46.5, -30, 5.85, mats=("wall_ext", "blocks"), top=SH + 0.3, ext=(True, False))
    wall_x(48.5, -30, 5.85, mats=("blocks", "wall_ext"), top=SH + 0.3, ext=(True, False))
    wall_y(-30, 46.5, 48.5, mats=("wall_ext", "blocks"), gaps=[(47.0, 48.0, 2.1)], top=SH + 0.3, ext=(False, False))
    for x in range(-27, 6, 6):
        troffer(x, 47.5, SH, 1.2, 0.3, m="light_green")
    props.box(-29.85, 48.22, 2.3, 5.85, 48.32, 2.4, "metal"); props.box(-29.85, 48.05, 2.36, 5.85, 48.12, 2.43, "rust")
    for x in (-24.5, -16.5, -8.5, -0.5):
        baked.box(x, 46.65, 0, x + 0.9, 46.7, 2.05, "door_paint", skip="z-y-")
        props.box(x - 0.05, 46.65, 0, x, 46.72, 2.1, "metal", skip="z-"); props.box(x + 0.9, 46.65, 0, x + 0.95, 46.72, 2.1, "metal", skip="z-")
        props.box(x + 0.72, 46.7, 0.98, x + 0.82, 46.76, 1.02, "chrome")
    model("1970s/Fire_Extinguisher", -4.0, 48.35, 0.75)
    model("1970s/Mop_Bucket_70s", -13.0, 48.0, 0, a=2.2, solid=True)
    model("1970s/Exit_Sign_70s_Hanging", -27.0, 47.5, SH, a=-math.pi / 2, remap={"exit_face": "exit_glow"})
    props.box(-21, 46.66, 0, -19.6, 47.0, 0.95, "metal_dark", skip="z-"); collide(-21, 46.65, -19.6, 47.0)
    z.set_probe(-12, 47.5, 1.5, box=(-30, 46.5, 0, 6, 48.5, SH))
    dp = z.P(-30, 47.5, 1.05)
    info["hall"] = {"rect": z.R([-30, 46.5, 5.85, 48.5]), "bath_door": {"p": dp, "w": 1.0, "h": 2.1}}
    g = door_leaf("bath_door", 1.0, 2.1, m="door_stall")
    extra(g)
    return info
