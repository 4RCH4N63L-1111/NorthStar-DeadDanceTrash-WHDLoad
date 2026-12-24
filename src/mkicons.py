#!/usr/bin/env python3
"""Build the Workbench icons for the Dead Dance Trash WHDLoad install.

The project icon shows "DDT" rendered with ImageMagick in the 4 colour
Workbench palette. Writes:
  <out>/DeadDanceTrash.info       project icon, default tool WHDLoad
  <out>/../DeadDanceTrash.info    drawer icon for the install drawer
and, if an install package drawer is given:
  <pkg>/DeadDanceTrash.inf        the project icon, the installer renames it
  <pkg>/Install.info              runs Installer on the install script
  <pkg>/ReadMe.info               shows the ReadMe
  <pkg>/../<pkg>.info             drawer icon for the package
Needs ImageMagick (magick) for scaling and dithering.

usage: mkicons.py <install drawer> [<install package drawer>]
"""
import os
import struct
import subprocess
import sys
import tempfile

WB_PALETTE = [(0xaa, 0xaa, 0xaa), (0x00, 0x00, 0x00), (0xff, 0xff, 0xff), (0x66, 0x88, 0xbb)]
ICON_W, ICON_H = 52, 36
README_TOOL = 'SYS:Utilities/MultiView'
FONT = subprocess.run(['fc-match', '-f', '%{file}', 'sans:bold'],
                      capture_output=True, text=True).stdout or 'sans'


def icon_pixels():
    with tempfile.TemporaryDirectory() as tmp:
        pal = os.path.join(tmp, 'pal.ppm')
        out = os.path.join(tmp, 'out.ppm')
        with open(pal, 'wb') as f:
            f.write(b'P6 4 1 255\n' + b''.join(bytes(c) for c in WB_PALETTE))
        subprocess.run(['magick', '-size', '%dx%d' % (ICON_W, ICON_H), 'xc:#aaaaaa',
                        '-fill', '#000000', '-draw', 'rectangle 2,2 %d,%d' % (ICON_W - 3, ICON_H - 3),
                        '-font', FONT, '+antialias', '-pointsize', '15',
                        '-fill', '#6688bb', '-gravity', 'north', '-annotate', '+1+5', 'DDT',
                        '-fill', '#ffffff', '-annotate', '+0+4', 'DDT',
                        '-pointsize', '8', '-fill', '#aaaaaa', '-annotate', '+0+23', 'NorthStar',
                        '+dither', '-remap', pal, '-depth', '8', out], check=True)
        data = open(out, 'rb').read()
    body = data.split(maxsplit=4)[4]
    idx = []
    for i in range(0, ICON_W * ICON_H * 3, 3):
        rgb = tuple(body[i:i + 3])
        idx.append(min(range(4), key=lambda k: sum((a - b) ** 2 for a, b in zip(rgb, WB_PALETTE[k]))))
    return [idx[y * ICON_W:(y + 1) * ICON_W] for y in range(ICON_H)]


def drawer_pixels():
    w, h = 40, 22
    rows = [[0] * w for _ in range(h)]
    for y in range(h):
        for x in range(w):
            if y in (4, h - 1) or x in (0, w - 1):
                rows[y][x] = 1
            elif y > 4:
                rows[y][x] = 3 if y < 8 else 0
        if y < 4:
            for x in range(2, 16):
                rows[y][x] = 1 if y == 0 or x in (2, 15) else 3
    for x in range(14, 26):
        rows[13][x] = 1
    return rows


def install_pixels():
    """a floppy disk with an arrow pointing into it"""
    w, h = 40, 26
    rows = [[0] * w for _ in range(h)]
    x0, y0, dw, dh = 14, 4, 22, 21
    for y in range(y0, y0 + dh):
        for x in range(x0, x0 + dw):
            edge = y in (y0, y0 + dh - 1) or x in (x0, x0 + dw - 1)
            rows[y][x] = 1 if edge else 3
    for y in range(y0 + 1, y0 + 7):              # shutter
        for x in range(x0 + 5, x0 + 16):
            rows[y][x] = 0 if x not in (x0 + 5, x0 + 15) else 1
    for x in range(x0 + 11, x0 + 14):
        for y in range(y0 + 2, y0 + 6):
            rows[y][x] = 1
    for y in range(y0 + 10, y0 + dh - 2):         # label
        for x in range(x0 + 3, x0 + dw - 3):
            rows[y][x] = 2
    for y in (y0 + 12, y0 + 14, y0 + 16):
        for x in range(x0 + 5, x0 + dw - 5):
            rows[y][x] = 1
    ay = 13                                      # arrow
    for x in range(1, 11):
        for y in (ay - 1, ay, ay + 1):
            rows[y][x] = 2 if y == ay else 1
    for i in range(5):
        for y in range(ay - 4 + i, ay + 5 - i):
            rows[y][9 + i] = 2 if abs(y - ay) < 4 - i else 1
    return rows


def readme_pixels():
    """a page of text with a folded corner"""
    w, h = 26, 26
    rows = [[0] * w for _ in range(h)]
    for y in range(1, h - 1):
        for x in range(3, w - 3):
            rows[y][x] = 1 if (y in (1, h - 2) or x in (3, w - 4)) else 2
    for i in range(6):                           # folded corner
        for x in range(w - 4 - 6 + i, w - 3):
            if 1 + i < h:
                rows[1 + i][x] = 0
        rows[1 + i][w - 10 + i] = 1
        rows[6][w - 10 + i] = 1
    for y in range(5, h - 4, 3):
        for x in range(6, w - 7 if y < 8 else w - 6):
            rows[y][x] = 3
    return rows


def image_struct(rows, depth=2):
    h, w = len(rows), len(rows[0])
    rowbytes = ((w + 15) // 16) * 2
    planes = b''
    for p in range(depth):
        for row in rows:
            line = bytearray(rowbytes)
            for x, c in enumerate(row):
                if c & (1 << p):
                    line[x >> 3] |= 0x80 >> (x & 7)
            planes += bytes(line)
    hdr = struct.pack('>hhhhhIBBI', 0, 0, w, h, depth, 1, (1 << depth) - 1, 0, 0)
    return hdr + planes, w, h


def amiga_string(s):
    b = s.encode('latin-1') + b'\0'
    return struct.pack('>I', len(b)) + b


def disk_object(rows, dtype, default_tool=None, tooltypes=None, stack=0):
    img, w, h = image_struct(rows)
    gadget = struct.pack('>IhhhhHHHIIIiIHI',
                         0, 0, 0, w, h + 1,
                         0x0004,          # GFLG_GADGIMAGE, complement highlight
                         0x0003,          # RELVERIFY | GADGIMMEDIATE
                         0x0001,          # BOOLGADGET
                         1, 0, 0, 0, 0, 0,
                         0)               # UserData 0: classic icon
    dobj = struct.pack('>HH', 0xE310, 1) + gadget + struct.pack(
        '>BBIIiiIIi', dtype, 0,
        1 if default_tool else 0,
        1 if tooltypes else 0,
        -0x80000000, -0x80000000,         # NO_ICON_POSITION
        1 if dtype == 2 else 0,           # DrawerData
        0, stack)
    out = dobj
    if dtype == 2:
        # struct NewWindow + CurrentX/Y
        out += struct.pack('>hhhhBBIIIIIIIhhhhH', 50, 30, 320, 120, 0xff, 0xff,
                           0, 0x0240027f, 0, 0, 0, 0, 0, 80, 40, -1, -1, 1)
        out += struct.pack('>ii', 0, 0)
    out += img
    if default_tool:
        out += amiga_string(default_tool)
    if tooltypes:
        out += struct.pack('>I', (len(tooltypes) + 1) * 4)
        for t in tooltypes:
            out += amiga_string(t)
    return out


def main():
    drawer = sys.argv[1].rstrip('/')
    proj = disk_object(icon_pixels(), 4, 'WHDLoad',
                       ['SLAVE=DeadDanceTrash.slave', 'PRELOAD'], stack=8192)
    open(os.path.join(drawer, 'DeadDanceTrash.info'), 'wb').write(proj)
    open(drawer + '.info', 'wb').write(disk_object(drawer_pixels(), 2))
    if len(sys.argv) > 2:
        pkg = sys.argv[2].rstrip('/')
        open(os.path.join(pkg, 'DeadDanceTrash.inf'), 'wb').write(proj)
        open(os.path.join(pkg, 'Install.info'), 'wb').write(
            disk_object(install_pixels(), 4, 'Installer',
                        ['APPNAME=DeadDanceTrash', 'LOG=FALSE', 'PRETEND=FALSE',
                         'MINUSER=AVERAGE'], stack=16384))
        open(os.path.join(pkg, 'ReadMe.info'), 'wb').write(
            disk_object(readme_pixels(), 4, README_TOOL, stack=8192))
        open(pkg + '.info', 'wb').write(disk_object(drawer_pixels(), 2))


if __name__ == '__main__':
    main()
