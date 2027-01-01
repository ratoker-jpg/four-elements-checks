"""The emblem of a participant: a square picture of plain shapes. No text, links, scripts, styles or outside files.
    python emblem.py emblem.svg"""
import re, sys
import xml.etree.ElementTree as ET

SHAPES = {"svg", "g", "rect", "circle", "ellipse", "line", "polyline", "polygon", "path"}
ATTRS = {"viewBox", "width", "height", "x", "y", "x1", "y1", "x2", "y2", "cx", "cy", "r", "rx", "ry", "d", "points",
         "fill", "stroke", "stroke-width", "stroke-linejoin", "stroke-linecap", "opacity", "fill-opacity",
         "stroke-opacity", "fill-rule", "transform", "version"}
SVG = "{http://www.w3.org/2000/svg}"
COLOR = re.compile(r"^(none|#[0-9a-fA-F]{3}|#[0-9a-fA-F]{6}|black|white)$")
NUMBERS = re.compile(r"^[\d\s.,+\-eE]*$")
PATH = re.compile(r"^[MmLlHhVvCcSsQqTtAaZz\d\s.,+\-eE]*$")
TRANSFORM = re.compile(r"^(\s*(translate|scale|rotate|matrix|skewX|skewY)\([\d\s.,+\-eE]*\))*\s*$")


def problem(data):
    """"" or what is wrong with the emblem (bytes)."""
    if len(data) > 16 * 1024:
        return "эмблема больше 16 КиБ"
    try:
        text = data.decode("utf-8-sig")
    except UnicodeDecodeError:
        return "не UTF-8"
    if "<!" in text.replace("<!--", "") or "<?" in re.sub(r"^\s*<\?xml [^>]*\?>", "", text):
        return "объявления и инструкции XML запрещены"
    try:
        root = ET.fromstring(text)
    except ET.ParseError as e:
        return "не разбирается: %s" % e
    if root.tag != SVG + "svg":
        return "нужен корень svg с xmlns=\"http://www.w3.org/2000/svg\""
    box = root.get("viewBox", "").split()
    if len(box) != 4 or box[2] != box[3]:
        return "нужен квадратный viewBox"
    count = 0
    for node in root.iter():
        count += 1
        name = node.tag[len(SVG):] if node.tag.startswith(SVG) else node.tag
        if name not in SHAPES:
            return "разрешены только простые фигуры, не <%s>" % name[:40]
        if (node.text or "").strip() or (node.tail or "").strip():
            return "текст запрещён"
        for key, value in node.attrib.items():
            if key not in ATTRS:
                return "свойство %s запрещено" % key[:40]
            if key in ("fill", "stroke"):
                good = COLOR.match(value)
            elif key == "d":
                good = PATH.match(value)
            elif key == "transform":
                good = TRANSFORM.match(value)
            elif key in ("stroke-linejoin", "stroke-linecap", "fill-rule"):
                good = re.match(r"^[a-z]+$", value)
            else:
                good = NUMBERS.match(value)
            if not good:
                return "значение %s не подходит" % key
    if count > 200:
        return "слишком много фигур"
    return ""


if __name__ == "__main__":
    with open(sys.argv[1], "rb") as f:
        wrong = problem(f.read())
    print(wrong or "эмблема годится")
    sys.exit(1 if wrong else 0)
