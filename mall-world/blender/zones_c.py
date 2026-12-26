"""The way out, such as it is: the toilets that go on for ever, the hospital corridor
that widens into an airport, the door with daylight round its edges, the beach,
the trolley, and the school."""
from lib import *      # noqa: F401,F403
import materials       # noqa: F401
from zones_a import person, yaw3
from zones_b import SHORE, UP_Z, gate_seats, shell

BX, BY = 9.0, 5.6
ODOOR = (30.6, 31.55)      # the office door in the school hall (x from, to)


def toilet(xc, s, back, v):
    """A toilet against the wall at y = back, facing the aisle (s = +1: north-side stall).  v picks what is wrong with it."""
    yb = back - s * 0.52
    body = "porcelain_stain" if v in (1, 4, 5) else "porcelain"
    if v == 5:      # gone: a capped pipe and a stain
        props.cyl(xc, back - s * 0.12, 0, 0.16, 0.06, "rust", segs=8)
        props.box(xc - 0.3, min(yb - 0.25, yb + 0.25), 0.004, xc + 0.3, max(yb - 0.25, yb + 0.25), 0.006, "grime", skip="z-x-x+y-y+")
        return
    props.lathe(xc, yb, [(0.11, 0.0), (0.13, 0.14), (0.19, 0.32), (0.205, 0.40), (0.19, 0.41), (0.15, 0.36), (0.06, 0.22), (0.0, 0.2)], body, segs=14, sx=0.86, sy=1.16)
    props.lathe(xc, yb, [(0.0, 0.3), (0.14, 0.3)], "grime" if v == 4 else "glass_dark", segs=12, sx=0.86, sy=1.16)
    if v != 2:
        props.lathe(xc, yb, [(0.13, 0.412), (0.21, 0.418), (0.21, 0.435), (0.13, 0.43)], "white" if v != 1 else "dark", segs=14, sx=0.88, sy=1.18)
    if v != 3:
        y0, y1 = sorted((back - s * 0.02, back - s * 0.2))
        props.box(xc - 0.2, y0, 0.4, xc + 0.2, y1, 0.78, body, skip="z-")
        if v != 1:
            props.box(xc - 0.21, y0 - 0.01, 0.78, xc + 0.21, y1 + 0.01, 0.81, body)
        props.box(xc + 0.12, min(back - s * 0.2, back - s * 0.22), 0.66, xc + 0.17, max(back - s * 0.2, back - s * 0.22), 0.69, "chrome")
    else:
        props.cyl(xc, back - s * 0.08, 0.2, 0.62, 0.035, "rust", segs=8)
    y0, y1 = sorted((back, back - s * 0.75))
    collide(xc - 0.22, y0, xc + 0.22, y1)


def build_bath():
    z = Zone("bath", atlas="D", kind="cell", period=(BX, BY), repeat=2, bake_at=(-300, 300, 0), density=1.5, cluster="bath")
    H, hx, hy, A, SD = 2.7, BX / 2, BY / 2, 1.1, 1.5
    XA = -hx + 1.2
    N = 6
    w = (hx - XA) / N
    baked.rect_up(-hx, -hy, hx, hy, 0, "bath_floor")
    baked.rect_down(-hx, -hy, hx, hy, H, "ceiling_plain")
    blockers.box(-hx, -hy, H + 0.02, hx, hy, H + 0.4, "dark")
    for s in (-1, 1):
        back = s * (A + SD)
        baked.box(XA, min(back, s * hy), 0, hx, max(back, s * hy), H, "bath_wall", skip="z-z+" + ("y+" if s > 0 else "y-"), solid=True)
        ylo, yhi = sorted((s * A, back))
        props.box(XA, s * A - 0.02, 1.95, hx, s * A + 0.02, 2.0, "metal")
        for i in range(N + 1):
            x = XA + i * w
            props.box(x - 0.016, ylo, 0.2, x + 0.016, yhi, 1.95, "partition")
            collide(x - 0.04, ylo, x + 0.04, yhi)
        for i in range(N):
            x0, x1 = XA + i * w, XA + (i + 1) * w
            for (a, b) in ((x0, x0 + 0.3), (x1 - 0.3, x1)):
                props.box(a, s * A - 0.016, 0.2, b, s * A + 0.016, 1.95, "partition")
                collide(a, s * A - 0.04, b, s * A + 0.04)
            toilet((x0 + x1) / 2, s, back, (i * 7 + (3 if s > 0 else 0) + i // 2) % 6)
            if (i + (s > 0)) % 3 == 0:
                props.box(x0 + 0.02, back - s * 0.9 - 0.06, 0.62, x0 + 0.1, back - s * 0.9 + 0.06, 0.74, "paper")
    for k, x in enumerate((-2.6, 0.5, 3.4)):
        emit.rect_down(x - 0.6, -0.09, x + 0.6, 0.09, H - 0.03, "light_cool" if k != 1 else "light_dim")
        props.box(x - 0.64, -0.13, H - 0.03, x + 0.64, 0.13, H, "white", skip="z+z-")
    emit.rect_down(-hx + 0.3, 1.6, -hx + 0.9, 1.78, H - 0.03, "light_green")
    props.cyl(-0.9, 0.0, 0.0, 0.006, 0.09, "metal_dark", segs=10)
    wet = Zone.cur.g["glass"]
    wet.lathe(1.7, 0.35, [(0.0, 0.004), (0.5, 0.004)], "water", segs=14, sx=1.5, sy=0.7)
    wet.lathe(-3.9, -1.9, [(0.0, 0.004), (0.4, 0.004)], "water", segs=12, sx=0.9, sy=1.3)
    for (px, py, r) in ((0.2, -0.6, 0.3), (3.1, 0.7, 1.1), (-2.2, 0.5, 2.0), (-3.8, 1.2, 0.5)):
        c, sn = math.cos(r) * 0.07, math.sin(r) * 0.07
        props.poly([(px - c, py - sn, 0.005), (px + sn, py - c, 0.005), (px + c, py + sn, 0.005), (px - sn, py + c, 0.005)], "paper")
    z.set_probe(0.6, 0, 1.5, box=(-13.5, -A, 0, 13.5, A, H))
    g = door_leaf("stall_door", w - 0.6, 1.75, m="door_stall", bar=False, t=0.03)
    extra(g)
    return {"period": [BX, BY], "aisle": A, "x0": XA, "w": w, "n": N, "h": H, "door_stall": 2}


# ------------------------------------------------------------------ hospital corridor -> airport
def build_hospital():
    off = (-300, -200, 0)
    info = {}
    z = Zone("hosp", atlas="D", off=off, cluster="hosp")
    H, W, L1, L2 = 2.6, 1.25, 34.0, 64.0
    room(-W, 0.15, W, L1, H, "floor_vct_green", roof=True)
    wall_x(0.0, -W, W, mats=("wall_ext", "wall_hosp"), gaps=[(-0.45, 0.45, 2.08)], top=H + 0.3)
    wall_y(-W, 0.15, L1, mats=("wall_ext", "wall_hosp"), top=H + 0.3, ext=(False, False))
    wall_y(W, 0.15, L1, mats=("wall_hosp", "wall_ext"), top=H + 0.3, ext=(False, False))
    blockers.box(-1.6, -3, -0.2, 1.6, -0.16, 3.2, "dark")
    for sx in (-1, 1):
        xi = sx * (W - T / 2)
        props.box(min(xi, xi - sx * 0.07), 0.8, 0.86, max(xi, xi - sx * 0.07), L1, 0.93, "wood")
        props.box(min(xi, xi - sx * 0.02), 0.3, 0.25, max(xi, xi - sx * 0.02), L1, 0.45, "trim")
        for y in (5, 11, 17, 23, 29):
            y0 = y + (0.0 if sx < 0 else 2.6)
            baked.box(min(xi, xi - sx * 0.04), y0, 0, max(xi, xi - sx * 0.04), y0 + 1.1, 2.08, "door_wood", skip="z-" + ("x-" if sx < 0 else "x+"))
            for yy in (y0 - 0.06, y0 + 1.1):
                props.box(min(xi, xi - sx * 0.06), yy, 0, max(xi, xi - sx * 0.06), yy + 0.06, 2.14, "metal", skip="z-")
            props.box(min(xi, xi - sx * 0.06), y0 - 0.06, 2.08, max(xi, xi - sx * 0.06), y0 + 1.16, 2.14, "metal")
            props.box(min(xi - sx * 0.04, xi - sx * 0.05), y0 + 0.35, 1.35, max(xi - sx * 0.04, xi - sx * 0.05), y0 + 0.75, 1.75, "glass_dark")
            props.box(min(xi - sx * 0.04, xi - sx * 0.1), y0 + 0.92, 0.98, max(xi - sx * 0.04, xi - sx * 0.1), y0 + 1.02, 1.02, "chrome")
    for y in range(2, 34, 4):
        troffer(0, y, H, 1.2, 0.6, m="light_cool", along="y")
    model("1970s/Waiting_Chairs_70s", W - 0.5, 8.6, 0, a=-math.pi / 2, solid=True)
    model("1970s/Waiting_Chairs_70s", -W + 0.5, 20.6, 0, a=math.pi / 2, solid=True)
    model("1970s/Wall_Clock_70s", -W + T / 2, 14.5, 2.0, a=math.pi / 2, s=1.3)
    model("1970s/Fire_Extinguisher", W - T / 2, 26.2, 0.7, a=-math.pi / 2)
    model("1970s/Exit_Sign_70s_Hanging", 0, 31.5, H, remap={"exit_face": "exit_glow"})
    # a gurney left against the wall
    gx, gy = -0.62, 14.2
    props.box(gx - 0.33, gy, 0.62, gx + 0.33, gy + 1.9, 0.74, "white"); props.box(gx - 0.31, gy + 1.45, 0.74, gx + 0.31, gy + 1.85, 0.82, "paper")
    props.box(gx - 0.35, gy - 0.02, 0.56, gx + 0.35, gy + 1.92, 0.62, "metal")
    for (a, b) in ((-0.3, 0.1), (0.3, 0.1), (-0.3, 1.8), (0.3, 1.8)):
        props.box(gx + a - 0.02, gy + b - 0.02, 0.1, gx + a + 0.02, gy + b + 0.02, 0.56, "metal", skip="z-z+")
        props.limb((gx + a - 0.02, gy + b, 0.06), (gx + a + 0.02, gy + b, 0.06), 0.06, 0.06, "dark", segs=8)
    collide(gx - 0.35, gy, gx + 0.35, gy + 1.9)
    z.set_probe(0, 12, 1.5, box=(-W, 0.15, 0, W, 70, H))

    # the corridor forgets how wide it is
    wf = lambda y: W + (20 - W) * ((y - L1) / (L2 - L1)) ** 2
    hf = lambda y: H + (8.0 - H) * ((y - L1) / (L2 - L1)) ** 1.5
    NS = 6
    for k in range(NS):
        ya, yb = L1 + (L2 - L1) * k / NS, L1 + (L2 - L1) * (k + 1) / NS
        wa, wb, ha, hb = wf(ya), wf(yb), hf(ya), hf(yb)
        fl = "floor_vct_green" if k < 2 else "carpet_airport"
        wm = "wall_hosp" if k < 2 else "wall_air"
        baked.poly([(-wa, ya, 0), (wa, ya, 0), (wb, yb, 0), (-wb, yb, 0)], fl)
        baked.poly([(-wa, ya, ha), (-wb, yb, hb), (wb, yb, hb), (wa, ya, ha)], "ceiling")
        baked.poly([(-wa, ya, 0), (-wb, yb, 0), (-wb, yb, hb), (-wa, ya, ha)], wm)
        baked.poly([(wb, yb, 0), (wa, ya, 0), (wa, ya, ha), (wb, yb, hb)], wm)
        blockers.box(-wb - 0.4, ya, hb + 0.3, wb + 0.4, yb, hb + 0.6, "dark")
        for j in range(8):
            y0, y1 = ya + (yb - ya) * j / 8, ya + (yb - ya) * (j + 1) / 8
            collide(-wf(y1) - 0.6, y0, -wf(y0), y1); collide(wf(y0), y0, wf(y1) + 0.6, y1)
        for xx in ([0.0] if wa < 4 else [-wa * 0.5, 0.0, wa * 0.5]):
            troffer(xx, ya + 1.3, ha, 1.2, 0.6, m="light_cool" if k < 2 else "light_panel", along="y")
    hp = z.P(-0.45, 0.0)
    info["entry"] = z.P(0, 0)
    info["door"] = {"hinge": [hp[0], hp[2]], "w": 0.9}
    info["flare"] = [z.P(0, L1)[2], z.P(0, L2)[2]]
    extra(door_leaf("hosp_door", 0.9, 2.08, m="door_wood", bar=False, window=True))

    # ---- the airport: a flight to catch -----------------------------------------------------------
    z = Zone("airport", atlas="D", off=off, cluster="hosp")
    AH, Y0, Y1 = 8.0, L2, L2 + 52.0
    baked.rect_up(-20, Y0, 20, Y1, 0, "carpet_airport"); baked.rect_down(-20, Y0, 20, Y1, AH, "ceiling")
    blockers.box(-20.4, Y0, AH + 0.02, 20.4, Y1 + 0.3, AH + 0.4, "dark")
    wall_y(-20, Y0, Y1, mats=("wall_ext", "wall_air"), gaps=[(Y0 + 4, Y1 - 4, 6.0)], top=AH + 0.4, ext=(False, False))
    baked.box(-20.15, Y0 + 4, 0, -19.85, Y1 - 4, 0.5, "wall_air", skip="z-x-y-y+")
    glass.poly([(-20, Y0 + 4, 0.5), (-20, Y1 - 4, 0.5), (-20, Y1 - 4, 6.0), (-20, Y0 + 4, 6.0)], "glass", two_sided=True)
    for k in range(12):
        yy = Y0 + 4 + (Y1 - Y0 - 8) * k / 11
        props.box(-20.08, yy - 0.06, 0.5, -19.92, yy + 0.06, 6.0, "metal_dark", skip="z-z+")
    props.box(-20.08, Y0 + 4, 3.2, -19.92, Y1 - 4, 3.3, "metal_dark")
    emit.poly([(-22.5, Y0 + 4, 0), (-22.5, Y1 - 4, 0), (-22.5, Y1 - 4, 6.2), (-22.5, Y0 + 4, 6.2)], "daylight_soft")
    baked.rect_up(-22.5, Y0 + 4, -20.15, Y1 - 4, 0, "wall_ext")
    blockers.box(-23, Y0 + 3.4, -0.2, -22.6, Y1 - 3.4, 6.6, "dark"); blockers.box(-23, Y0 + 3.4, 6.22, -20.2, Y1 - 3.4, 6.6, "dark")
    blockers.box(-23, Y0 + 3.4, -0.2, -20.2, Y0 + 3.9, 6.6, "dark"); blockers.box(-23, Y1 - 3.9, -0.2, -20.2, Y1 - 3.4, 6.6, "dark")
    collide(-20.2, Y0, -19.8, Y1)
    wall_y(20, Y0, Y1, mats=("wall_air", "wall_ext"), top=AH + 0.4, ext=(False, False))
    wall_x(Y1, -20, 20, mats=("wall_air", "wall_ext"), gaps=[(-0.5, 0.5, 2.1)], top=AH + 0.4)
    xi = 20 - T / 2
    seats = []
    for gi, gy in enumerate((Y0 + 9, Y0 + 24, Y0 + 39)):
        baked.box(xi - 0.05, gy - 1.0, 0, xi, gy + 1.0, 2.2, "door_paint", skip="z-x+")
        props.box(xi - 0.07, gy - 0.02, 0, xi - 0.05, gy + 0.02, 2.2, "dark"); props.box(xi - 0.09, gy - 1.08, 0, xi, gy - 1.0, 2.28, "metal", skip="z-")
        props.box(xi - 0.09, gy + 1.0, 0, xi, gy + 1.08, 2.28, "metal", skip="z-"); props.box(xi - 0.09, gy - 1.08, 2.2, xi, gy + 1.08, 2.28, "metal")
        sign(xi - 0.02, gy, 3.1, 2.4, 0.62, "w", (1.0, 0.8, 0.3), glow=2.5, kind="small")
        baked.box(16.6, gy - 2.9, 0, 17.4, gy - 1.5, 1.08, "counter", skip="z-", mats={"z+": "laminate"}, solid=True)
        for gx in (5.5, 9.0, 12.5):
            seats += gate_seats(gx, gy - 2.2, 8, +1 if gx != 9.0 else -1)
    for gx in (-15.5, -12.0):
        for gy in (Y0 + 8, Y0 + 22, Y0 + 36):
            seats += gate_seats(gx, gy, 8, -1 if gx < -13 else +1, m="seat_blue")
    for cy in (Y0 + 12, Y0 + 28, Y0 + 44):
        for cx in (-6.5, 6.5):
            baked.box(cx - 0.4, cy - 0.4, 0, cx + 0.4, cy + 0.4, AH, "wall_air", skip="z-z+", solid=True)
    for by in (Y0 + 17, Y0 + 35):
        props.box(-2.7, by, 3.5, 2.7, by + 0.22, 5.9, "dark")
        for bx in (-2.2, 2.2):
            props.box(bx - 0.03, by + 0.08, 5.9, bx + 0.03, by + 0.14, AH, "metal_dark", skip="z-z+")
        sign(0, by - 0.02, 4.7, 5.0, 2.2, "s", (1.0, 0.74, 0.3), glow=2.0, kind="board")
    panels(-18, Y0 + 2, 18, Y1 - 2, AH, sx=6, sy=6.5, w=1.2, d=1.2)
    for (px, py) in ((-18.3, Y0 + 2.2), (18.3, Y0 + 16.5), (-18.3, Y1 - 2.2), (18.3, Y1 - 2.0)):
        planter(px, py, 0.7, tall=True)
    bin_(4.0, Y0 + 14); bin_(-9.5, Y0 + 30); bin_(4.0, Y0 + 45)
    # the door at the far end: plain, and daylight all round its edges
    emit.poly([(-0.5, Y1 + 0.1, 0), (0.5, Y1 + 0.1, 0), (0.5, Y1 + 0.1, 2.1), (-0.5, Y1 + 0.1, 2.1)], "daylight")
    blockers.box(-0.8, Y1 + 0.16, -0.2, 0.8, Y1 + 0.5, 2.5, "dark")
    props.box(-0.56, Y1 - 0.17, 0, -0.5, Y1 - 0.13, 2.16, "metal", skip="z-"); props.box(0.5, Y1 - 0.17, 0, 0.56, Y1 - 0.13, 2.16, "metal", skip="z-")
    props.box(-0.56, Y1 - 0.17, 2.1, 0.56, Y1 - 0.13, 2.16, "metal")
    z.set_probe(0, Y0 + 24, 1.6, box=(-20, Y0 - 12, 0, 20, Y1, AH))
    rr = random.Random(11)
    who = ["man_a", "woman_a", "man_b", "woman_b", "girl", "boy"]
    for k in rr.sample(range(len(seats)), 9):
        sx_, sy_, a = seats[k]
        person("sit", who[k % 6], sx_, sy_, a)
    person("idle", "man_a", -1.2, Y0 + 13.5, math.pi / 2); person("idle", "woman_b", 1.6, Y0 + 14.2, math.pi / 2)
    for wk, path in (("woman_a", [(-3, Y0 + 3), (-3, Y1 - 5), (2.5, Y1 - 5), (2.5, Y0 + 3)]), ("man_b", [(15, Y0 + 3), (15, Y1 - 4), (-9, Y1 - 4), (-9, Y0 + 3)]),
                     ("boy", [(-17.5, Y0 + 5), (-17.5, Y1 - 6), (-10, Y1 - 6), (-10, Y0 + 5)])):
        person("walk", wk, path=path)
    hp = z.P(-0.47, Y1 - 0.08)
    info["day_door"] = {"hinge": [hp[0], hp[2]], "w": 0.94, "p": z.P(0, Y1 - 0.3)}
    info["boards"] = [z.P(0, Y0 + 17, 4.7), z.P(0, Y0 + 35, 4.7)]
    info["airport"] = z.R([-20, Y0, 20, Y1])
    extra(door_leaf("day_door", 0.94, 2.07, m="door_paint", bar=True))
    return info


# ------------------------------------------------------------------ the beach
SEA_Y0, SEA_LEVEL = -44.0, 0.045       # where the sand starts to fall away; how far the water lies below the beach


def seabed(s):
    """Depth of the sand, s metres out from SEA_Y0."""
    return 0.035 * s + 0.0006 * s * s


def flag(x, y, z0, z1, length, m, nu=10, nv=4):
    """A flag flying east from a pole: thin cloth, the light comes through it. u runs from the pole to the free edge."""
    for i in range(nu):
        for j in range(nv):
            u0, u1, v0, v1 = i / nu, (i + 1) / nu, j / nv, (j + 1) / nv
            props.poly([(x + u0 * length, y, z0 + v0 * (z1 - z0)), (x + u1 * length, y, z0 + v0 * (z1 - z0)),
                        (x + u1 * length, y, z0 + v1 * (z1 - z0)), (x + u0 * length, y, z0 + v1 * (z1 - z0))], m,
                       uvs=[(u0, v0), (u1, v0), (u1, v1), (u0, v1)], two_sided=True, smooth=True)


def parasol(x, y, m0, m1, r=1.35, z=2.05, rise=0.38, segs=12):
    """An open beach umbrella: striped cloth you can see the sun through from underneath."""
    props.cyl(x, y, 0, z + rise + 0.06, 0.022, "pole", segs=6)
    for k in range(segs):
        a0, a1 = 2 * math.pi * k / segs, 2 * math.pi * (k + 1) / segs
        props.poly([(x + r * math.cos(a0), y + r * math.sin(a0), z), (x + r * math.cos(a1), y + r * math.sin(a1), z), (x, y, z + rise)],
                   m0 if k % 2 else m1, uvs=[(0, 0), (0, 1), (0, 0.5)], two_sided=True)


WAVE_LEN = 0.0


def wave_mesh():
    """The wave: a plunging breaker as tall as a skyscraper, stopped.

    Its section is drawn as a curve (foot, hollow face, the lip pitching out over it, the back), resampled evenly
    along its length, swept along the shore and then pushed about so that no two stretches of it are alike:
    the crest rises and falls, the lip throws further in places, and the whole skin carries swell.
    uv = (metres along / 100, t) where t runs 0 at the foot to 1 at the tip of the lip, then on over the back.
    Two more strips are spray: falling from the lip (t 2..3) and blown back off the crest (t 3..4)."""
    global WAVE_LEN
    # (y, z): the viewer stands at +y
    pts = [(-520, 0), (-590, 6), (-640, 28), (-682, 80), (-712, 150), (-724, 220), (-718, 290), (-698, 350), (-664, 398), (-626, 424),
           (-596, 432), (-578, 424), (-570, 409)]
    back = [(-574, 428), (-592, 446), (-622, 452), (-662, 444), (-720, 420), (-800, 380)]

    def spline(p, n):
        p = [p[0]] + list(p) + [p[-1]]
        out = []
        for i in range(1, len(p) - 2):
            p0, p1, p2, p3 = (np.array(q, float) for q in p[i - 1:i + 3])
            for t in np.linspace(0, 1, n, endpoint=False):
                out.append(0.5 * ((2 * p1) + (-p0 + p2) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t + (-p0 + 3 * p1 - 3 * p2 + p3) * t ** 3))
        out.append(np.array(p[-2], float))
        return np.array(out)

    def even(c, n):
        d = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(c, axis=0), axis=1))])
        u = np.linspace(0, d[-1], n)
        return np.column_stack([np.interp(u, d, c[:, 0]), np.interp(u, d, c[:, 1])]), d[-1]

    face, L1 = even(spline(pts, 24), 72)
    rear, L2_ = even(spline([pts[-1]] + back, 16), 22)
    WAVE_LEN = L1
    prof = np.vstack([face, rear[1:]])
    tt = np.concatenate([np.linspace(0, 1, len(face)), 1 + np.linspace(0, L2_ / L1, len(rear))[1:]])
    NX = 520
    xs = np.linspace(-3600, 3600, NX + 1)
    n_big, n_mid, n_fine, n_skin = fbm(1024, 2.6, 901), fbm(1024, 2.0, 902), fbm(1024, 1.6, 903), fbm(1024, 2.2, 904, lo=3)

    def tex(a, u, v):
        return a[(np.asarray(v * 1024).astype(int)) % 1024, (np.asarray(u * 1024).astype(int)) % 1024]

    rise = 1.0 + 0.16 * (tex(n_big, xs / 5200, 0.3) - 0.5) + 0.07 * (tex(n_mid, xs / 900, 0.7) - 0.5)       # crest height along the shore
    throw = 26.0 * (tex(n_mid, xs / 1500, 0.13) - 0.45) + 9.0 * (tex(n_fine, xs / 260, 0.6) - 0.5)            # how far the lip has pitched
    bow = 0.00003 * xs * xs
    P = np.zeros((NX + 1, len(prof), 3))
    for k, ((py, pz), t) in enumerate(zip(prof, tt)):
        up = np.clip(pz / 432.0, 0, 1)
        lip = np.clip((min(t, 1.0) - 0.72) / 0.28, 0, 1) ** 2 if t <= 1.0 else max(0.0, 1.0 - (t - 1.0) * 5.0)
        P[:, k, 0] = xs
        P[:, k, 1] = py + bow + throw * lip + 18.0 * (tex(n_big, xs / 2400 + 0.21, t * 0.35) - 0.5) * up
        P[:, k, 2] = pz * (1 + (rise - 1) * up ** 1.5)
    # swell on the skin: pushed along the surface normal, long up the face and short across it
    du = np.gradient(P, axis=0); dv = np.gradient(P, axis=1)
    nrm = np.cross(dv, du); nrm /= np.maximum(np.linalg.norm(nrm, axis=2, keepdims=True), 1e-9)
    U, V = np.meshgrid(xs, tt * L1, indexing="ij")
    amp = (1.2 + 7.0 * np.clip(P[..., 2] / 432.0, 0, 1) ** 1.5) * np.clip(P[..., 2] / 25.0, 0, 1)
    skin = (tex(n_skin, U / 420, V / 1300) - 0.5) * 2.0 + (tex(n_fine, U / 130, V / 420 + 0.3) - 0.5) * 0.8
    P += nrm * (skin * amp)[..., None]
    P[..., 2] = np.maximum(P[..., 2], -0.6)
    for i in range(NX):
        for k in range(len(prof) - 1):
            q = [tuple(P[i, k]), tuple(P[i + 1, k]), tuple(P[i + 1, k + 1]), tuple(P[i, k + 1])]
            unlit.poly(q, "wave", uvs=[(xs[i] / 100, tt[k]), (xs[i + 1] / 100, tt[k]), (xs[i + 1] / 100, tt[k + 1]), (xs[i], tt[k + 1]) if False else (xs[i] / 100, tt[k + 1])], smooth=True)
    # spray: a curtain falling from the lip, and spindrift torn back off the crest
    tip = P[:, len(face) - 1]
    top = P[:, len(face) - 1 + int(np.argmax(rear[1:, 1]))]
    for i in range(NX):
        for (edge, d0, d1, t0) in ((tip, (0, 4.0, -2.0), (0, 16.0, -70.0), 2.0), (top, (0, -2.0, 1.0), (0, -70.0, 34.0), 3.0)):
            a, b = edge[i], edge[i + 1]
            la, lb = 0.55 + 0.9 * tex(n_fine, xs[i] / 330, t0 * 0.21), 0.55 + 0.9 * tex(n_fine, xs[i + 1] / 330, t0 * 0.21)
            q = [(a[0], a[1] + d0[1], a[2] + d0[2]), (b[0], b[1] + d0[1], b[2] + d0[2]),
                 (b[0], b[1] + d1[1] * lb, b[2] + d1[2] * lb), (a[0], a[1] + d1[1] * la, a[2] + d1[2] * la)]
            unlit.poly(q, "wave", uvs=[(xs[i] / 100, t0), (xs[i + 1] / 100, t0), (xs[i + 1] / 100, t0 + 0.999), (xs[i] / 100, t0 + 0.999)], smooth=True, two_sided=False)


def build_shore():
    ox, oy = SHORE
    off = (ox, oy, 0)
    info = {}
    sea = Zone("sea", atlas="E", off=off, cluster="shore")
    unlit.rect_up(-2600, SEA_Y0, 2600, 500, 0, "sand", chunk=9000)
    # the sand goes on under the water, getting deeper (the game's water shader knows the same curve)
    steps = (0, 2, 5, 9, 14, 22, 34, 50, 75, 116)
    for a, c in zip(steps, steps[1:]):
        for xa in range(-2600, 2600, 650):
            unlit.poly([(xa, SEA_Y0 - c, -seabed(c)), (xa + 650, SEA_Y0 - c, -seabed(c)), (xa + 650, SEA_Y0 - a, -seabed(a)), (xa, SEA_Y0 - a, -seabed(a))], "sand", smooth=True)
    unlit.rect_up(-4500, -4500, 4500, SEA_Y0 + 0.5, -SEA_LEVEL, "ocean", chunk=20000)
    wave_mesh()
    sea.meta["waveLen"] = round(WAVE_LEN, 2)
    sea.set_probe(0, -22, 2.5)

    b = Zone("beach", atlas="E", off=off, cluster="shore")
    b.set_probe(0, 0, 0, share="sea")
    BH = 13.9
    F = "facade"
    props.poly([(-50, 0, 0), (-0.55, 0, 0), (-0.55, 0, BH), (-50, 0, BH)], F)
    props.poly([(0.55, 0, 0), (50, 0, 0), (50, 0, BH), (0.55, 0, BH)], F)
    props.poly([(-0.55, 0, 2.15), (0.55, 0, 2.15), (0.55, 0, BH), (-0.55, 0, BH)], F)
    props.poly([(-0.55, 0.12, 0), (0.55, 0.12, 0), (0.55, 0.12, 2.15), (-0.55, 0.12, 2.15)], "door_paint")
    props.box(-0.61, -0.03, 0, -0.55, 0.12, 2.2, "metal", skip="z-"); props.box(0.55, -0.03, 0, 0.61, 0.12, 2.2, "metal", skip="z-")
    props.box(-0.61, -0.03, 2.15, 0.61, 0.12, 2.21, "metal")
    emit.box(-0.2, -0.1, 2.45, 0.2, -0.02, 2.57, "exit_glow")
    props.poly([(-50, 80, 0), (-50, 0, 0), (-50, 0, BH), (-50, 80, BH)], F)
    props.poly([(50, 80, 0), (-50, 80, 0), (-50, 80, BH), (50, 80, BH)], F)
    props.poly([(50, 0, 0), (50, 43.7, 0), (50, 43.7, BH), (50, 0, BH)], F)
    props.poly([(50, 46.3, 0), (50, 80, 0), (50, 80, BH), (50, 46.3, BH)], F)
    props.poly([(50, 43.7, 2.5), (50, 46.3, 2.5), (50, 46.3, BH), (50, 43.7, BH)], F)
    blockers.box(-50, 0, BH, 50, 80, BH + 0.3, "dark")
    collide(-50, 0, 50, 0.3)
    # the school door, round the side: brick, a canopy, both leaves standing open
    props.box(50, 39, 0, 50.25, 43.7, 5.2, "brick", skip="x-z-"); props.box(50, 46.3, 0, 50.25, 51, 5.2, "brick", skip="x-z-")
    props.box(50, 43.7, 2.5, 50.25, 46.3, 5.2, "brick", skip="x-")
    props.box(50.25, 42.6, 2.62, 52.6, 47.4, 2.8, "trim")
    for yy in (42.8, 47.2):
        props.cyl(52.4, yy, 0, 2.62, 0.05, "pole", segs=8)
    for yy, y2 in ((43.64, 43.7), (46.3, 46.36)):
        props.box(50.25, yy, 0.02, 51.5, y2, 2.45, "door_paint")
        props.box(50.5, yy - 0.004, 1.2, 51.2, y2 + 0.004, 2.1, "glass_dark")
    for wy in (40.2, 48.4):
        props.box(50.25, wy, 1.0, 50.28, wy + 1.6, 2.3, "glass_dark"); props.box(50.25, wy - 0.06, 0.94, 50.3, wy + 1.66, 1.0, "trim")
    sign(50.25 + 0.02, 45.0, 3.7, 4.2, 0.62, "e", (0.92, 0.88, 0.74), glow=0.5)
    props.cyl(55.0, 39.5, 0, 9.5, 0.05, "pole", segs=8)
    props.rect_up(52.8, 0.3, 54.6, 60, 0.03, "stone", chunk=200)
    # the road the trolley runs on
    props.rect_up(-140, -12.6, 61, -5.4, 0.02, "asphalt", chunk=400); props.rect_up(54.6, -5.4, 61, 96, 0.02, "asphalt", chunk=400)
    for dy in (-0.72, 0.72):
        props.box(-140, -9 + dy - 0.035, 0.02, 46, -9 + dy + 0.035, 0.05, "metal")
        props.box(57.8 + dy - 0.035, 2, 0.02, 57.8 + dy + 0.035, 96, 0.05, "metal")
    # fences at both ends of the sand, and from the building's corners
    def fence(x0, y0, x1, y1):
        n = max(1, int(math.hypot(x1 - x0, y1 - y0) / 3))
        for k in range(n + 1):
            px, py = x0 + (x1 - x0) * k / n, y0 + (y1 - y0) * k / n
            props.cyl(px, py, 0, 1.9, 0.035, "pole", segs=6)
        e = 0.02
        for zz in (0.5, 1.2, 1.85):
            props.box(min(x0, x1) - e, min(y0, y1) - e, zz, max(x0, x1) + e, max(y0, y1) + e, zz + 0.04, "pole")
        collide(min(x0, x1) - 0.15, min(y0, y1) - 0.15, max(x0, x1) + 0.15, max(y0, y1) + 0.15)
    fence(100, -47, 100, 2); fence(62, 0.4, 100, 0.4); fence(-102, 0.4, -50, 0.4); fence(-102, -47, -102, -38)
    collide(50, 0.25, 62, 0.55)      # where the road goes through: only the trolley does
    collide(-112, -54, 112, -53.4); collide(100, -54, 100.4, -47); collide(-102.4, -54, -102, -47)
    # the hotel on the shore: somebody is having a party on the top floor
    hx0, hy0, hx1, hy1, HT = -128, -36, -104, -12, 54.0
    props.box(hx0, hy0, 0, hx1, hy1, HT, "hotel", skip="z-")
    for q in ([(hx1 + 0.06, hy0, HT - 3.4), (hx1 + 0.06, hy1, HT - 3.4), (hx1 + 0.06, hy1, HT - 0.4), (hx1 + 0.06, hy0, HT - 0.4)],
              [(hx0, hy0 - 0.06, HT - 3.4), (hx1, hy0 - 0.06, HT - 3.4), (hx1, hy0 - 0.06, HT - 0.4), (hx0, hy0 - 0.06, HT - 0.4)],
              [(hx1, hy1 + 0.06, HT - 3.4), (hx0, hy1 + 0.06, HT - 3.4), (hx0, hy1 + 0.06, HT - 0.4), (hx1, hy1 + 0.06, HT - 0.4)]):
        emit.poly(q, "hotel_top", uvs=[(0, 0), (1, 0), (1, 1), (0, 1)])
    props.box(hx1, -27, 3.0, hx1 + 4.5, -21, 3.25, "trim"); props.box(hx1 + 0.02, -25.6, 0, hx1 + 0.06, -22.4, 2.5, "glass_dark")
    for yy in (-26.6, -21.4):
        props.cyl(hx1 + 4.2, yy, 0, 3.0, 0.07, "pole", segs=8)
    collide(hx0, hy0, hx1 + 0.3, hy1)
    # the amusement park past the fence: running, with nobody at the controls and pieces of track missing
    cx, cy = 150.0, -18.0
    NP = 96
    pts = []
    for k in range(NP):
        t = 2 * math.pi * k / NP
        pts.append((cx + 36 * math.cos(t), cy + 14 * math.sin(t) + 6 * math.sin(2 * t), 13 + 6 * math.sin(3 * t + 0.6) + 3 * math.cos(2 * t)))
    gaps = set(range(20, 27)) | set(range(60, 64))
    for k in range(NP):
        a, c = Vector(pts[k]), Vector(pts[(k + 1) % NP])
        d = (c - a); side = Vector((-d.y, d.x, 0)).normalized() * 0.5
        if k not in gaps:
            for sg in (-1, 1):
                props.limb(a + side * sg, c + side * sg, 0.07, 0.07, "coaster_red", segs=5, caps=False)
            props.limb(a - side, a + side, 0.04, 0.04, "coaster", segs=4, caps=False)
        if k % 4 == 0:
            props.cyl(a.x, a.y, 0, a.z - 0.15, 0.1, "coaster", segs=6)
            if k % 8 == 0 and a.z > 8:
                props.limb((a.x + 3, a.y, 0), (a.x, a.y, a.z * 0.7), 0.06, 0.06, "coaster", segs=4, caps=False)
    wx, wy, wz, wr = 178.0, 6.0, 16.0, 13.0
    for yy in (wy - 0.6, wy + 0.6):
        ring = [(wx + wr * math.cos(2 * math.pi * k / 36), yy, wz + wr * math.sin(2 * math.pi * k / 36)) for k in range(37)]
        props.tube(ring, 0.1, "coaster", segs=5)
        for k in range(0, 36, 3):
            props.limb((wx, yy, wz), ring[k], 0.04, 0.04, "coaster", segs=4, caps=False)
        props.limb((wx - 6, yy, 0), (wx, yy, wz), 0.14, 0.1, "coaster", segs=6); props.limb((wx + 6, yy, 0), (wx, yy, wz), 0.14, 0.1, "coaster", segs=6)
    for k in range(0, 36, 3):
        a = 2 * math.pi * k / 36
        gx_, gz_ = wx + wr * math.cos(a), wz + wr * math.sin(a)
        props.box(gx_ - 0.6, wy - 0.5, gz_ - 1.5, gx_ + 0.6, wy + 0.5, gz_ - 0.4, "coaster_red" if k % 2 else "trolley_cream")
    props.box(103.5, -15, 0, 106.5, -12, 2.6, "trolley_cream", skip="z-"); props.box(103.2, -15.3, 2.6, 106.8, -11.7, 2.75, "trolley_red")
    emit.poly([(103.48, -12.4, 1.1), (103.48, -14.6, 1.1), (103.48, -14.6, 2.1), (103.48, -12.4, 2.1)], "light_warm")
    for yy in (-24, -16):
        props.cyl(100, yy, 0, 4.2, 0.09, "pole", segs=8)
    props.box(99.9, -24, 3.6, 100.1, -16, 4.3, "trolley_red")
    sign(100 - 0.12, -20, 3.95, 6.5, 0.6, "w", (1.0, 0.85, 0.4), glow=1.0)
    # things left on the sand
    rr = random.Random(5)
    for k in range(7):
        ux, uy = -70 + k * 22 + rr.uniform(-4, 4), -27 + rr.uniform(-5, 5)
        props.cyl(ux, uy, 0, 2.1, 0.025, "pole", segs=6)
        props.cyl(ux, uy, 1.2, 2.15, 0.16, "cloth_%d" % rr.randrange(8), segs=8, r_top=0.03)
        for dx in (-1.1, 1.0):
            m = "cloth_%d" % rr.randrange(8)
            props.box(ux + dx - 0.3, uy - 0.9, 0.24, ux + dx + 0.3, uy + 0.5, 0.28, m)
            props.poly([(ux + dx - 0.3, uy + 0.5, 0.28), (ux + dx + 0.3, uy + 0.5, 0.28), (ux + dx + 0.3, uy + 0.95, 0.8), (ux + dx - 0.3, uy + 0.95, 0.8)], m, two_sided=True)
            for (a, c) in ((-0.28, -0.85), (0.28, -0.85), (-0.28, 0.45), (0.28, 0.45)):
                props.box(ux + dx + a - 0.015, uy + c - 0.015, 0, ux + dx + a + 0.015, uy + c + 0.015, 0.24, "wood_pale", skip="z-z+")
            collide(ux + dx - 0.3, uy - 0.9, ux + dx + 0.3, uy + 0.9)
    for k, (ux, uy) in enumerate(((-58.0, -33.5), (-11.5, -36.0), (30.5, -32.0), (71.0, -35.5))):
        parasol(ux, uy, "flag_%d" % (k % 2 * 3), "flag_2")
        collide(ux - 0.06, uy - 0.06, ux + 0.06, uy + 0.06)
    # a row of flags along the top of the beach
    for k, fx in enumerate((-86, -62, -38, -14, 14, 38, 62, 86)):
        props.cyl(fx, -14.0, 0, 5.4, 0.04, "pole", segs=6)
        flag(fx + 0.04, -14.0, 4.05, 5.3, 1.9, "flag_%d" % (k % 4))
        collide(fx - 0.08, -14.08, fx + 0.08, -13.92)
    props.cyl(4.0, -5.0, 0, 2.6, 0.04, "pole", segs=8); props.box(3.7, -5.03, 2.1, 4.3, -4.97, 2.6, "dark")
    sign(4.0, -5.03 - 0.02, 2.35, 0.5, 0.4, "s", (1.0, 0.9, 0.5), glow=0.5, kind="small")
    sp = b.P(0, -1.6)
    info["spawn"] = [sp[0], 0, sp[2], math.pi]
    info["water"] = b.P(0, SEA_Y0)[2]
    info["sea"] = {"z0": b.P(0, SEA_Y0)[2], "level": -SEA_LEVEL, "a": 0.035, "b": 0.0006}
    info["route"] = [[b.P(x, y)[0], b.P(x, y)[2]] for (x, y) in ((-150, -9), (-90, -9), (-40, -9), (0, -9), (40, -9), (51, -8), (56.6, -3), (57.8, 6), (57.8, 25), (57.8, 45))]
    info["hotel"] = b.P(-116, -24, HT - 2)
    info["park"] = b.P(cx, cy, 10)
    info["coaster"] = {"pts": [b.P(*p) for p in pts], "gaps": sorted(gaps)}
    info["school_door"] = b.P(50.6, 45.0)

    # ---- the trolley -------------------------------------------------------------------------------
    t = Zone("trolley", atlas="E", kind="object", bake_at=(ox + 20, oy - 9, 0), cluster="shore")
    t.set_probe(0, 0, 0, share="sea")
    L, Wd, FZ = 8.4, 2.3, 0.55
    props.box(-L / 2, -Wd / 2, FZ - 0.14, L / 2, Wd / 2, FZ, "trolley_floor")
    props.box(-L / 2 + 0.6, -0.8, 0.22, L / 2 - 0.6, 0.8, FZ - 0.14, "dark")
    for wx_ in (-2.7, 2.7):
        for wy_ in (-0.72, 0.72):
            props.limb((wx_, wy_ - 0.06, 0.36), (wx_, wy_ + 0.06, 0.36), 0.36, 0.36, "dark", segs=14)
    for s in (-1, 1):
        ya, yb = sorted((s * Wd / 2, s * (Wd / 2 - 0.05)))
        spans = ((-L / 2, -0.65), (0.65, L / 2))         # open in the middle on both sides
        for (a, c) in spans:
            props.box(a, ya, FZ, c, yb, FZ + 0.6, "trolley_red"); props.box(a, ya, FZ + 0.6, c, yb, FZ + 0.74, "trolley_cream")
            collide(a, ya - 0.1, c, yb + 0.1)
        for px in (-4.15, -2.5, -0.68, 0.68, 2.5, 4.15):
            props.box(px - 0.035, ya, FZ + 0.74 if abs(px) != 0.68 else FZ, px + 0.035, yb, 2.75, "trolley_cream", skip="z-z+")
    props.box(-L / 2 - 0.25, -Wd / 2 - 0.14, 2.75, L / 2 + 0.25, Wd / 2 + 0.14, 2.86, "trolley_cream")
    props.box(-L / 2 + 0.5, -0.6, 2.86, L / 2 - 0.5, 0.6, 3.1, "trolley_red"); props.box(-L / 2 + 0.3, -0.75, 3.1, L / 2 - 0.3, 0.75, 3.16, "trolley_cream")
    for lx in (-2.4, 0, 2.4):
        emit.box(lx - 0.12, -0.12, 2.69, lx + 0.12, 0.12, 2.75, "trolley_window", skip="z+")
    for e in (-1, 1):
        xa, xb = sorted((e * L / 2, e * (L / 2 - 0.06)))
        props.box(xa, -Wd / 2, FZ, xb, Wd / 2, FZ + 1.05, "trolley_red")
        emit.box(e * L / 2 - 0.02, -0.14, FZ + 0.45, e * L / 2 + 0.03, 0.14, FZ + 0.73, "trolley_window")
        props.box(e * (L / 2 + 0.02), -0.9, 0.18, e * (L / 2 + 0.3), 0.9, 0.3, "metal_dark")
        collide(min(e * L / 2, e * (L / 2 - 0.15)), -Wd / 2, max(e * L / 2, e * (L / 2 - 0.15)), Wd / 2)
    seats = []
    for bx in (-3.5, -2.35, -1.2, 1.45):
        for (y0, y1) in ((-1.05, -0.2), (0.2, 1.05)):
            props.box(bx - 0.22, y0, FZ + 0.4, bx + 0.22, y1, FZ + 0.45, "wood_slat")
            props.poly([(bx - 0.22, y0, FZ + 0.45), (bx - 0.22, y1, FZ + 0.45), (bx - 0.3, y1, FZ + 0.95), (bx - 0.3, y0, FZ + 0.95)], "wood_slat", two_sided=True)
            for yy in (y0 + 0.04, y1 - 0.04):
                props.box(bx - 0.2, yy - 0.02, FZ, bx + 0.2, yy + 0.02, FZ + 0.4, "metal_dark", skip="z-z+")
            seats.append((bx + 0.02, (y0 + y1) / 2))
    props.box(3.55, -0.2, FZ, 3.85, 0.2, FZ + 1.0, "metal_dark", skip="z-"); props.limb((3.7, 0.1, FZ + 1.0), (3.62, 0.22, FZ + 1.25), 0.02, 0.02, "brass", segs=6)
    who = ["woman_a", "man_a", "girl", "woman_b", "man_b", "boy", "man_a"]
    for k, (sx_, sy_) in enumerate(seats[:7]):
        person("applaud", who[k], sx_, sy_, 0.0, h=FZ, seat=1)
    person("drive", "man_b", 3.15, 0.0, 0.0, h=FZ)
    t.meta["trolley"] = {"deck": FZ, "seat": [seats[7][0], seats[7][1]], "len": L, "wide": Wd}
    return info


# ------------------------------------------------------------------ the school
def build_school():
    ox, oy = SHORE
    off = (ox, oy, 0.12)
    info = {"floor": 0.12}
    z = Zone("school", atlas="E", off=off, cluster="school")
    HH = 3.0
    room(26, 43.5, 49.85, 46.5, HH, "floor_school")
    wall_x(46.5, 26, 49.85, mats=("blocks", "wall_ext"), top=HH + 0.3, ext=(True, False))
    wall_x(43.5, 26, 49.85, mats=("blocks", "blocks"), gaps=[(35.5, 36.6, 2.1)], top=HH + 0.3, ext=(True, False))
    wall_y(26, 43.5, 46.5, mats=("wall_ext", "blocks"), top=HH + 0.3, ext=(False, False))
    wall_y(49.85, 43.5, 46.5, mats=("blocks", "wall_ext"), gaps=[(43.7, 46.3, 2.38)], top=HH + 0.3, ext=(False, False), t=0.2)
    lock = ["acc_teal", "acc_sage", "acc_butter"]
    x = 27.2
    k = 0
    while x < 47.2:
        if not (40.0 < x < 41.3 or ODOOR[0] - 0.42 < x < ODOOR[1] + 0.06):
            props.box(x, 46.0, 0.08, x + 0.36, 46.35, 1.86, lock[(k // 4) % 3], skip="y+")
            props.box(x + 0.27, 45.985, 1.0, x + 0.31, 46.0, 1.12, "metal")
            props.box(x + 0.06, 45.993, 1.55, x + 0.3, 46.0, 1.66, "dark")
        x += 0.38; k += 1
    collide(27.2, 46.0, 47.3, 46.5)
    # between two banks of lockers, a door that was not on any tour of the school
    d0, d1 = ODOOR
    yf = 46.5 - T / 2
    props.box(d0 - 0.5, yf - 0.03, 0.0, d1 + 0.5, yf, 2.3, "office_enamel", skip="y+z-")      # a steel surround, where lockers were
    yf -= 0.03
    props.box(d0, yf - 0.05, 0.0, d1, yf, 2.06, "office_panel", skip="y+z-")
    for (a, b) in ((d0 - 0.07, d0), (d1, d1 + 0.07)):
        props.box(a, yf - 0.09, 0.0, b, yf, 2.13, "office_trim", skip="y+z-")
    props.box(d0 - 0.07, yf - 0.09, 2.06, d1 + 0.07, yf, 2.13, "office_trim", skip="y+")
    props.box(d0 + 0.06, yf - 0.058, 0.02, d1 - 0.06, yf - 0.05, 0.26, "metal", skip="y+")
    props.cyl(d1 - 0.11, yf - 0.075, 0.98, 1.06, 0.03, "brass", segs=12, axis="y")
    props.box(d0 + 0.3, yf - 0.056, 1.52, d1 - 0.3, yf - 0.05, 1.6, "brass", skip="y+")
    props.box(40.3, 46.05, 0.5, 40.95, 46.35, 0.78, "porcelain"); props.box(40.5, 46.1, 0.78, 40.62, 46.2, 0.86, "chrome")
    rr = random.Random(3)
    for bx in (28.0, 31.4, 38.2, 44.0):
        props.box(bx, 43.65, 1.0, bx + 2.4, 43.69, 2.05, "wood_pale")
        for j in range(9):
            px, pz = bx + 0.12 + (j % 5) * 0.45 + rr.uniform(-0.03, 0.03), 1.1 + (j // 5) * 0.46 + rr.uniform(-0.03, 0.03)
            props.box(px, 43.69, pz, px + 0.3, 43.695, pz + 0.38, "paper_%d" % rr.randrange(5), skip="y-")
    model("1970s/Wall_Clock_70s", 37.4, 43.65, 2.25, a=math.pi, s=1.4)
    xw = 26 + T / 2 + 0.01
    emit.poly([(xw, 44.0, 0.1), (xw, 46.0, 0.1), (xw, 46.0, 2.25), (xw, 44.0, 2.25)], "daylight_soft")
    for yy in (43.95, 44.97, 46.0):
        props.box(xw, yy - 0.04, 0, xw + 0.06, yy + 0.04, 2.3, "metal_dark", skip="z-")
    props.box(xw, 43.95, 2.25, xw + 0.06, 46.04, 2.33, "metal_dark"); props.box(xw, 43.95, 1.0, xw + 0.05, 46.04, 1.06, "metal_dark")
    collide(26, 43.5, 26.3, 46.5)
    for xx in (29, 34, 39, 44, 48):
        troffer(xx, 45, HH, 1.2, 0.6)
    z.set_probe(38, 45, 1.4, box=(26, 43.5, 0, 50, 46.5, HH))

    c = Zone("classroom", atlas="E", off=off, cluster="school", density=1.2)
    Y0, Y1 = 35.5, 43.35
    room(30, Y0, 42, Y1, HH, "floor_vct")
    wall_y(30, Y0, Y1, mats=("wall_ext", "blocks"), top=HH + 0.3, ext=(True, False))
    wall_y(42, Y0, Y1, mats=("blocks", "wall_ext"), top=HH + 0.3, ext=(True, False))
    wall_x(Y0, 30, 42, mats=("wall_ext", "blocks"), top=HH + 0.3, ext=(False, False))
    yy = Y0 + T / 2 + 0.01
    for wx in (31.2, 34.8, 38.4):
        emit.poly([(wx + 2.4, yy, 1.0), (wx, yy, 1.0), (wx, yy, 2.4), (wx + 2.4, yy, 2.4)], "daylight_soft")
        for xx in (wx, wx + 1.2, wx + 2.4):
            props.box(xx - 0.03, yy, 1.0, xx + 0.03, yy + 0.05, 2.4, "white", skip="z-z+")
        for zz in (0.97, 1.7, 2.4):
            props.box(wx - 0.03, yy, zz, wx + 2.43, yy + 0.05, zz + 0.05, "white")
        for j in range(14):
            props.box(wx + 0.02, yy + 0.06, 1.72 + j * 0.05, wx + 2.38, yy + 0.09, 1.735 + j * 0.05, "paper")
    props.box(35.5, Y1 - 1.05, 0.02, 35.55, Y1, 2.08, "door_wood")
    if not model("1970s/Blackboard_70s", 30 + T / 2, 39.4, 0.8, a=math.pi / 2, s=1.7, remap={"chalk_notes": "glass_dark"}):
        props.box(30.15, 37.6, 0.9, 30.2, 41.2, 2.1, "glass_dark"); props.box(30.15, 37.55, 0.84, 30.26, 41.25, 0.9, "wood")
    model("1970s/Wall_Clock_70s", 30 + T / 2, 41.9, 2.3, a=math.pi / 2, s=1.3)
    props.box(31.4, 38.6, 0.7, 32.2, 40.2, 0.75, "wood"); collide(31.4, 38.6, 32.2, 40.2)
    for (a, b) in ((31.45, 38.65), (32.15, 38.65), (31.45, 40.15), (32.15, 40.15)):
        props.box(a - 0.025, b - 0.025, 0, a + 0.025, b + 0.025, 0.7, "metal", skip="z-z+")
    chair(31.0, 39.4, 0.0)
    for i, cx in enumerate((34.4, 36.2, 38.0, 39.8)):
        for j, cy in enumerate((36.9, 38.5, 40.1, 41.7)):
            props.box(cx - 0.3, cy - 0.23, 0.56, cx + 0.3, cy + 0.23, 0.59, "wood_pale")
            for (a, b) in ((-0.26, -0.19), (0.26, -0.19), (-0.26, 0.19), (0.26, 0.19)):
                props.box(cx + a - 0.012, cy + b - 0.012, 0, cx + a + 0.012, cy + b + 0.012, 0.56, "metal", skip="z-z+")
            chair(cx + 0.5, cy, math.pi, m="seat_blue" if (i + j) % 3 else "seat_plastic", seat_h=0.34)
            collide(cx - 0.3, cy - 0.23, cx + 0.3, cy + 0.23)
    dx, dy = 36.2, 40.1
    props.box(dx - 0.12, dy - 0.1, 0.59, dx + 0.1, dy + 0.18, 0.593, "paper_1"); props.limb((dx + 0.14, dy - 0.1, 0.596), (dx + 0.2, dy + 0.06, 0.596), 0.006, 0.006, "brass", segs=5)
    shelves_y(36.6, 42.6, 42 - T / 2, -1, m="shelf_books", h=1.1)
    model("1970s/Coat_Hooks_70s", 38.5, Y1 + 0.0, 1.25, a=0.0, s=1.2)
    troffer(34, 39.5, HH, m="light_dim"); troffer(38.5, 39.5, HH, m="light_dim")
    c.set_probe(36, 39.5, 1.3, box=(30, Y0, 0, 42, Y1, HH))
    info["class"] = c.R([30.2, Y0 + 0.2, 41.8, Y1 - 0.1])
    info["desk"] = c.P(dx + 0.5, dy)
    info["hall"] = z.R([26, 43.5, 50, 46.5])
    info["office_door"] = z.P((ODOOR[0] + ODOOR[1]) / 2, 45.6)
    return info


# ------------------------------------------------------------------ the office
OFFICE = (300.0, -305.0)


def file_cabinet(x0, y0, x1, y1, face, drawers=4, h=1.32, m="office_enamel"):
    """A steel filing cabinet; face = the side its drawers open to ('w' or 's')."""
    baked.box(x0, y0, 0.0, x1, y1, h, m, skip="z-", solid=True)
    dh = (h - 0.08) / drawers
    for i in range(drawers):
        z0 = 0.05 + i * dh
        if face == "w":
            props.box(x0 - 0.012, y0 + 0.015, z0 + 0.012, x0, y1 - 0.015, z0 + dh - 0.012, m, skip="x+")
            props.box(x0 - 0.04, (y0 + y1) / 2 - 0.07, z0 + dh * 0.62, x0 - 0.012, (y0 + y1) / 2 + 0.07, z0 + dh * 0.62 + 0.018, "chrome", skip="x+")
            props.box(x0 - 0.016, (y0 + y1) / 2 - 0.05, z0 + dh * 0.78, x0 - 0.012, (y0 + y1) / 2 + 0.05, z0 + dh * 0.78 + 0.035, "paper", skip="x+")
        else:
            props.box(x0 + 0.015, y0 - 0.012, z0 + 0.012, x1 - 0.015, y0, z0 + dh - 0.012, m, skip="y+")
            props.box((x0 + x1) / 2 - 0.07, y0 - 0.04, z0 + dh * 0.62, (x0 + x1) / 2 + 0.07, y0 - 0.012, z0 + dh * 0.62 + 0.018, "chrome", skip="y+")
            props.box((x0 + x1) / 2 - 0.05, y0 - 0.016, z0 + dh * 0.78, (x0 + x1) / 2 + 0.05, y0 - 0.012, z0 + dh * 0.78 + 0.035, "paper", skip="y+")


def build_office():
    """The back office: a windowless room behind the lockers, where the tests are given. Late 1980s: painted block,
    one wall of walnut-print panelling, loop carpet, a drop ceiling with one tube working, a steel desk.
    The furniture is photographed (Poly Haven); the game loads it and lights it (see native/world.gd)."""
    ox, oy = OFFICE
    z = Zone("office", atlas="F", off=(ox, oy, 0.0), cluster="office")
    W, D, H = 6.3, 4.9, 2.5
    X0, Y0, X1, Y1 = T / 2, T / 2, W - T / 2, D - T / 2          # the faces of the walls, inside
    room(0, 0, W, D, H, "office_carpet", ceil="office_ceil")
    wall_x(0, 0, W, mats=("wall_ext", "office_block"), top=H + 0.3)
    wall_x(D, 0, W, mats=("office_panel", "wall_ext"), top=H + 0.3)
    wall_y(0, 0, D, mats=("wall_ext", "office_block"), top=H + 0.3, ext=(False, False))
    wall_y(W, 0, D, mats=("office_block", "wall_ext"), top=H + 0.3, ext=(False, False))
    collide(0, 0, W, Y0); collide(0, Y1, W, D); collide(0, 0, X0, D); collide(X1, 0, W, D)
    # skirting, and the panelling's grooves and rail
    b = 0.012
    baked.box(X0, Y0, 0, X1, Y0 + b, 0.1, "office_base", skip="y-z-")
    baked.box(X0, Y1 - b, 0, X1, Y1, 0.1, "office_base", skip="y+z-")
    baked.box(X0, Y0, 0, X0 + b, Y1, 0.1, "office_base", skip="x-z-")
    baked.box(X1 - b, Y0, 0, X1, Y1, 0.1, "office_base", skip="x+z-")
    x = X0 + 0.4
    while x < X1 - 0.1:
        props.box(x - 0.004, Y1 - 0.003, 0.1, x + 0.004, Y1, H, "office_groove", skip="y+z-z+")
        x += 0.406
    # the door you came in by (it is shut)
    d0, d1 = 0.75, 1.68
    baked.box(d0, Y0, 0.0, d1, Y0 + 0.045, 2.05, "office_panel", skip="y-z-")
    for (a, c) in ((d0 - 0.07, d0), (d1, d1 + 0.07)):
        baked.box(a, Y0, 0.0, c, Y0 + 0.07, 2.12, "office_trim", skip="y-z-")
    baked.box(d0 - 0.07, Y0, 2.05, d1 + 0.07, Y0 + 0.07, 2.12, "office_trim", skip="y-")
    props.cyl(d0 + 0.1, Y0 + 0.07, 0.98, 1.06, 0.03, "brass", segs=12, axis="y")
    props.box(d0 + 0.05, Y0 + 0.045, 0.02, d1 - 0.05, Y0 + 0.052, 0.25, "metal", skip="y-")
    props.box(d1 + 0.2, Y0, 1.14, d1 + 0.28, Y0 + 0.012, 1.26, "white", skip="y-")                 # light switch
    props.box(d1 + 0.232, Y0 + 0.012, 1.185, d1 + 0.248, Y0 + 0.02, 1.215, "white", skip="y-")
    props.box(4.9, Y0, 0.28, 4.98, Y0 + 0.01, 0.4, "white", skip="y-")                             # socket
    props.limb((d0 + 0.5, Y0 + 0.02, 1.78), (d0 + 0.5, Y0 + 0.09, 1.76), 0.008, 0.008, "brass", segs=6)   # coat hook
    # ceiling: one fixture works
    troffer(3.55, 2.25, H, 1.2, 0.6, "light_office")
    cx, cy = 1.5, 1.35
    props.rect_down(cx - 0.6, cy - 0.3, cx + 0.6, cy + 0.3, H - 0.012, "lens_off")
    for (a0, b0, a1, b1) in ((cx - 0.635, cy - 0.335, cx + 0.635, cy - 0.3), (cx - 0.635, cy + 0.3, cx + 0.635, cy + 0.335),
                             (cx - 0.635, cy - 0.3, cx - 0.6, cy + 0.3), (cx + 0.6, cy - 0.3, cx + 0.635, cy + 0.3)):
        props.box(a0, b0, H - 0.03, a1, b1, H, "white", skip="z+")
    props.box(4.9, 3.7, H - 0.02, 5.5, 4.3, H, "white", skip="z+")                                 # air grille
    for i in range(7):
        props.box(4.94, 3.74 + i * 0.08, H - 0.026, 5.46, 3.78 + i * 0.08, H - 0.02, "dark", skip="z+")
    # public address speaker, high on the panelled wall
    props.box(0.85, Y1 - 0.09, 1.95, 1.2, Y1, 2.3, "office_trim", skip="y+")
    props.box(0.9, Y1 - 0.095, 2.0, 1.15, Y1 - 0.09, 2.25, "dark", skip="y+")
    # cork board, east wall
    baked.box(X1 - 0.02, 0.8, 1.0, X1, 2.1, 1.9, "cork", skip="x+")
    for (a, c) in ((0.78, 0.8), (2.1, 2.12)):
        props.box(X1 - 0.03, a, 0.98, X1, c, 1.92, "office_trim", skip="x+")
    props.box(X1 - 0.03, 0.78, 0.98, X1, 2.12, 1.0, "office_trim", skip="x+"); props.box(X1 - 0.03, 0.78, 1.9, X1, 2.12, 1.92, "office_trim", skip="x+")
    rr = random.Random(11)
    for j in range(8):
        py, pz = 0.86 + (j % 4) * 0.3 + rr.uniform(-0.03, 0.03), 1.06 + (j // 4) * 0.4 + rr.uniform(-0.03, 0.03)
        props.box(X1 - 0.026, py, pz, X1 - 0.02, py + 0.22, pz + 0.29, "paper" if rr.random() < 0.6 else "paper_%d" % rr.randrange(5), skip="x+")
    # filing cabinets, east wall
    for i in range(3):
        file_cabinet(X1 - 0.64, 2.55 + i * 0.48, X1 - 0.01, 2.55 + i * 0.48 + 0.46, "w")
    scan_model("cardboard_box_01", X1 - 0.33, 3.05, 1.32, a=0.3, color=(0.45, 0.36, 0.22))
    # the desk, and who sits at it
    dx, dy = 3.55, 2.75
    scan_model("metal_office_desk", dx, dy, 0, a=math.pi, solid=True, color=(0.33, 0.34, 0.33))
    top = 0.788
    scan_model("modern_arm_chair_01", dx, dy + 1.02, 0, a=0.0, color=(0.06, 0.06, 0.06))
    collide(dx - 0.4, dy + 0.62, dx + 0.4, dy + 1.5)
    scan_model("SchoolChair_01", dx, dy - 0.86, 0, a=math.pi, color=(0.08, 0.10, 0.22))
    la = -2.25                                                            # the lamp's arm reaches in over the desk
    lx, ly = dx - 0.78, dy + 0.3
    scan_model("desk_lamp_arm_01", lx, ly, top, a=la, block=False)
    hx, hy, hz = lx - math.sin(la) * 0.2, ly + math.cos(la) * 0.2, top + 0.70
    tx, ty, tz = dx - 0.12, dy - 0.12, top
    aim = Vector((tx - hx, ty - hy, tz - hz)).normalized()
    side = aim.cross(Vector((0, 0, 1))).normalized(); up = side.cross(aim)
    c0 = Vector((hx, hy, hz))
    ring0 = [c0 + (side * math.cos(k * math.pi / 4) + up * math.sin(k * math.pi / 4)) * 0.045 for k in range(8)]
    ring1 = [c0 + aim * 0.13 + (side * math.cos(k * math.pi / 4) + up * math.sin(k * math.pi / 4)) * 0.12 for k in range(8)]
    ghost.poly([tuple(p) for p in ring0[::-1]], "lamp_warm")
    for k in range(8):
        blockers.poly([tuple(ring0[k]), tuple(ring0[(k + 1) % 8]), tuple(ring1[(k + 1) % 8]), tuple(ring1[k])], "dark", two_sided=True)
    blockers.poly([tuple(c0 - aim * 0.01 + (side * math.cos(k * math.pi / 4) + up * math.sin(k * math.pi / 4)) * 0.05) for k in range(8)], "dark", two_sided=True)
    # on the desk (the half nearest you is kept clear for the tests)
    scan_model("clipboard", dx + 0.35, dy + 0.22, top + 0.003, a=math.pi + 0.25, block=False)
    scan_model("office_notepads", dx + 0.66, dy - 0.02, top, a=math.pi - 0.2, s=0.5, block=False)
    scan_model("stationery_supplies", dx + 0.82, dy + 0.3, top + 0.074, a=2.6, block=False)
    scan_model("vintage_stapler", dx - 0.86, dy - 0.2, top + 0.013, a=0.9, block=False)
    scan_model("cassette_player", dx - 0.5, dy - 0.02, top, a=math.pi + 0.3, rx=-math.pi / 2, block=False)
    # the west wall: shelves of things nobody has asked for in years
    ss = 0.085
    sx, sy = X0 + 0.25, 3.0
    scan_model("steel_frame_shelves_01", sx, sy, 0, a=math.pi / 2, s=ss, color=(0.3, 0.22, 0.14))
    collide(X0, sy - 0.5, X0 + 0.5, sy + 0.5)
    lev = [1.06 * ss, 6.05 * ss, 11.05 * ss, 16.04 * ss, 21.04 * ss]
    scan_model("cardboard_box_01", sx, sy - 0.18, lev[0], a=math.pi / 2 + 0.1, color=(0.45, 0.36, 0.22))
    scan_model("book_encyclopedia_set_01", sx - 0.05, sy - 0.27, lev[2], a=math.pi / 2, block=False)
    scan_model("cardboard_box_01", sx, sy + 0.12, lev[1], a=math.pi / 2 - 0.15, s=0.9, color=(0.45, 0.36, 0.22))
    scan_model("vintage_video_camera", sx + 0.05, sy + 0.2, lev[3], a=math.pi / 2 + 0.45, s=1.6, block=False)   # it points at your chair
    scan_model("cardboard_box_01", sx, sy - 0.1, lev[4], a=math.pi / 2 + 0.05, s=0.85, color=(0.45, 0.36, 0.22))
    # corners
    scan_model("projector_screen", X0 + 0.75, Y1 - 0.75, 0, a=-0.75, s=1.0, color=(0.6, 0.6, 0.58))
    collide(X0 + 0.3, Y1 - 1.1, X0 + 1.2, Y1 - 0.3)
    cs = 0.62
    cxx, cyy, ca_ = X1 - 0.75, Y1 - 0.62, 0.0
    scan_model("industrial_storage_cart", cxx, cyy, 0, a=ca_, s=cs, solid=True, color=(0.16, 0.20, 0.12))
    scan_model("television_02", cxx, cyy, 1.35 * cs, a=0.5, s=1.25, color=(0.2, 0.2, 0.2))
    scan_model("SchoolDesk_01", X1 - 0.55, Y0 + 0.5, 0, a=-math.pi / 2, s=0.85, solid=True, color=(0.4, 0.3, 0.2))
    scan_model("cardboard_box_01", X1 - 0.55, Y0 + 0.5, 0.882 * 0.85, a=1.2, s=0.8, color=(0.45, 0.36, 0.22))
    # someone else is in the room, on a school chair by the shelves
    obx, oby = 1.25, 1.95
    oa = math.pi / 2 + 0.35
    scan_model("SchoolChair_01", obx, oby, 0, a=oa, color=(0.08, 0.10, 0.22))
    # on the walls
    scan_model("wall_clock", dx + 0.3, Y1, 2.05, a=0.0, block=False)
    scan_model("fire_alarm", d1 + 0.5, Y0, 1.42, a=math.pi, block=False)
    z.set_probe(3.0, 2.0, 1.3, box=(X0, Y0, 0, X1, Y1, H))
    return {"floor": 0.0, "room": z.R([X0, Y0, X1, Y1]), "door": z.P((d0 + d1) / 2, Y0 + 0.75), "seat": z.P(dx, dy - 0.72),
            "top": z.P(dx, dy - 0.2, top), "proctor": z.P(dx, dy + 0.98), "observer": z.P(obx, oby), "observer_yaw": round(oa, 4),
            "lamp": {"p": z.P(hx, hy, hz), "to": z.P(tx, ty, tz)}, "tv": z.P(cxx, cyy, 1.35 * cs + 0.26)}
