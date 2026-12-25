"""Draws the big mouse pointer: a fat yellow arrow with a dark edge, easy
for a small child to find. Run with: python3 art/ui/make_cursor.py"""
from PIL import Image, ImageDraw, ImageFilter

BIG = 1024
arrow = [(0.06, 0.04), (0.06, 0.8), (0.27, 0.62), (0.42, 0.95), (0.6, 0.87), (0.45, 0.55), (0.74, 0.55)]
points = [(x * BIG, y * BIG) for x, y in arrow]
shape = Image.new("L", (BIG, BIG), 0)
ImageDraw.Draw(shape).polygon(points, fill=255)
edge = shape.filter(ImageFilter.MaxFilter(63))
rim = shape.filter(ImageFilter.MinFilter(41))
picture = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
picture.paste((20, 26, 40, 255), mask=edge)
picture.paste((255, 255, 255, 255), mask=shape)
picture.paste((255, 196, 30, 255), mask=rim)
picture.resize((256, 256), Image.LANCZOS).save("art/ui/cursor.png")
