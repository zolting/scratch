"""Original, deterministic EPUB fixtures. No downloads or personal books."""
import random
import struct
import zipfile
import zlib

MIME = "application/epub+zip"
XHTML = "application/xhtml+xml"
CONTAINER = """<container xmlns="urn:oasis:names:tc:opendocument:xmlns:container" version="1.0">
<rootfiles><rootfile full-path="OPS/book.opf" media-type="application/oebps-package+xml"/></rootfiles></container>"""


def image(width, height, seed):
    def chunk(tag, data):
        return (struct.pack(">I", len(data)) + tag + data +
                struct.pack(">I", zlib.crc32(tag + data)))

    rng = random.Random(seed)
    rows = b"".join(b"\0" + rng.randbytes(width * 3) for _ in range(height))
    return (b"\x89PNG\r\n\x1a\n" +
            chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0)) +
            chunk(b"IDAT", zlib.compress(rows, 0)) + chunk(b"IEND", b""))


def page(body, title="River"):
    return (f'<html xmlns="http://www.w3.org/1999/xhtml" xmlns:epub="http://www.idpf.org/2007/ops">'
            f'<head><title>{title}</title></head><body>{body}</body></html>').encode()


def prose(rng, count):
    """Ragged multilingual sentences. Byte, code unit and grapheme counts all differ."""
    words = ("dawn water willow leaf restless silent ferry current eddy gentle trees orchard bank marsh "
             "crossing shelter reed grass sun shadow downstream upstream light Café naïve façade “quoted” "
             "don’t — … 河流 柳树 نهر 🧑‍🔬 🌊 e\u0301cluse").split()
    return " ".join(rng.choices(words, k=count))


def complicated(case):
    """Publisher-shaped markup: indented wrappers, inline runs, notes, nested lists, tables and figures."""
    rng = random.Random(6948)
    sections, paragraphs = (1, 1400) if case == "volume" else (24, 90)
    for i in range(sections):
        rows = [f'<h1 id="c{i}">Reach {i+1}</h1>']
        for j in range(paragraphs):
            n = rng.randrange(8, 90)
            rows.append(f'<p class="body">{prose(rng, n)} <span><em>{prose(rng, 3)}</em></span> '
                        f'<a id="r{i}-{j}" href="#n{i}-{j % 12}"><sup>{j % 12 + 1}</sup></a> {prose(rng, n // 2)}</p>')
            if j % 30 == 12:
                rows.append(f"<h2>Landing {j}</h2>\n<blockquote>\n<p>{prose(rng, 30)}</p>\n</blockquote>")
            if j % 45 == 20:
                rows.append("<ul>\n" + "\n".join(f"<li><p>{prose(rng, 12)}</p></li>" for _ in range(8)) + "\n</ul>")
            if j == 40:
                rows.append(f'<figure>\n<img src="plate{i % 4}.png" alt="Plate"/>\n<figcaption>The bank</figcaption>\n</figure>')
            if j == 60:
                cells = "".join(f"<tr><th>{k}</th><td>{prose(rng, 3)}</td></tr>\n" for k in range(5))
                rows.append(f"<table>\n{cells}</table>")
        if i % 6 == 0:
            # Wider than any measure, so it scrolls. WebKit gives a scroller its own layer.
            cells = "".join("<tr>" + "".join(f"<td>{'0' * 12}{k}.{m}</td>" for m in range(12)) + "</tr>\n" for k in range(4))
            rows.append(f"<table>\n{cells}</table>")
        rows.append("<ol>\n" + "\n".join(f'<li id="n{i}-{k}"><p>{prose(rng, 25)} <a href="#r{i}-{k}">Back</a></p></li>'
                                         for k in range(12)) + "\n</ol>")
        body = "\n".join(rows)
        yield f'\n<div class="wrap">\n<div class="inner">\n{body}\n</div>\n</div>\n'
    if case == "volume":
        return
    yield '\n<div>\n<img src="plate0.png" alt="Full page"/>\n</div>\n'
    entries = "\n".join(
        f'<li><p>{prose(rng, 2)}, <a href="p{k % 23 + 1}.xhtml#c{k % 23 + 1}">{k}</a></p>\n<ul>\n' +
        "\n".join(f'<li><p>{prose(rng, 3)}, <a href="p{m + 1}.xhtml">{m}</a></p></li>' for m in range(5)) +
        "\n</ul></li>" for k in range(320))
    yield f'\n<div>\n<section>\n<h1>Index</h1>\n<ul>\n{entries}\n</ul>\n</section>\n</div>\n'


def chapters(case):
    if case in ("complex", "volume"):
        yield from complicated(case)
        return
    if case in ("long", "single"):
        count = 40 if case == "long" else 1
        rng = random.Random(57167)
        vocabulary = ("dawn water willow leaf restless silent ferry current eddy gentle trees "
                      "above orchard bank marsh below sky road at the shallows crossing day rain "
                      "watcher carried away riverbank blue flowing reflections alone bend shelter "
                      "reed grass sun shadow beside downstream upstream summer light wide grey").split()
        words = rng.choices(vocabulary, k=120000)
        for i in range(count):
            start, end = i * 120000 // count, (i + 1) * 120000 // count
            body = "".join("<p>" + " ".join(words[j:j+60]) + "</p>" for j in range(start, end, 60))
            if i == 0:
                body += "<pre>é 🧑‍🔬\n溪流  نهر 123</pre><p>" + "z" * 2000 + "</p>"
            yield f"<h2>Reach {i+1}</h2>" + body
        return
    if case == "technical":
        yield ('<h1>Soundings</h1><pre>' + 'depth[i] ' * 60 + '</pre>'
               '<a href="p1.xhtml#key">Key</a><img alt="" src="absent.png"/>' +
               "".join(f'<img src="plate{i}.png" alt="Plate {i}"/>' for i in range(5)))
        yield '<table id="key"><tr><th>Location</th><td>Ford</td></tr></table>'
        return
    if case == "prose":
        paragraphs = [
            "In April the river took a shortcut through the pasture. By June the old bend was so still that "
            "swallows could skim it without breaking their reflections.",
            "A river leaves a record of its former course in the very ground it has abandoned. You can read it "
            "in the trees.",
            "I went back in October with a map and a pair of dry boots. A line of willows ran across the meadow, "
            "turning in a long arc where the map showed nothing at all.",
            "The farmer called it the lost water. He meant the ford, I think, though he pointed at the whole "
            "field. His father had watered horses there, and his father’s father had kept a punt tied to a post "
            "that now stood forty yards from anything wet.",
            "Maps are kinder to rivers than rivers are to maps. A blue line holds its place for a century while "
            "the bank beneath it slumps, heals and wanders off toward the lower ground.",
            "What stays behind is a habit of growth. Alder first, then willow, then the slow grasses that prefer "
            "their feet damp."]
        for title, first in (("A bend remembers", 0), ("The ford", 3), ("High water", 2)):
            yield f"<h1>{title}</h1>" + "".join(f"<p>{p}</p>" for p in paragraphs[first:] + paragraphs[:first])
        return
    repeated = "<p>The water was still.</p>"
    yield ('<h1 id="bend">The bend</h1><p>Old riverbeds leave a trace. You can read it in the trees.</p>'
           '<p hidden="">HIDDEN_CANARY</p><p><a href="note.xhtml#n">Oxbows</a></p>' + repeated)
    yield ('<h2 id="trees">Willows</h2><p>The willows followed the old bank.</p>' + repeated +
           '<h3 id="orchard">The orchard</h3><p>The orchard ended here.</p>'
           '<figure><img src="map.png" alt="Bend"/><figcaption>The old river</figcaption></figure>')
    yield '<h1>Flood</h1><p>Spring covered the ford.</p>'
    yield '<h1>Orchard</h1><p>Fruit drifted past.</p>'
    yield '<h1>Crossing</h1><p>We took the ferry.</p>'
    yield '<h1>Ledger</h1><p>Mara planted the willows. FIFTH_CANARY</p>'


def build(path, case):
    version = 2 if case == "river2" else 3
    manifest, spine, nav = [], [], []
    with zipfile.ZipFile(path, "w") as archive:
        def put(name, content, stored=False):
            archive.writestr(zipfile.ZipInfo(name), content, compress_type=(
                zipfile.ZIP_STORED if stored else zipfile.ZIP_DEFLATED))

        def item(key, href, mime, data, attrs=""):
            manifest.append(f'<item id="{key}" href="{href}" media-type="{mime}"{attrs}/>')
            if data is not None:
                put("OPS/" + href.replace("%20", " "), data, mime == "image/png")

        put("mimetype", "x" * len(MIME) if case == "bad-mime" else MIME, True)
        put("META-INF/container.xml", "<container/>" if case == "bad-container" else CONTAINER)
        for i, body in enumerate(chapters(case)):
            href = f"p{i}.xhtml" if i else "the%20bend.xhtml"
            if case == "revised" and i == 0:
                body = "<p>REVISED_CANARY</p>" + body
            data = page(body)
            if case == "image-only" and i == 1:
                data = page('<img src="map.png" alt="Bend"/>')
            if case == "deep" and i == 1:
                data = page('<div>' * 100 + "nested" + '</div>' * 100)
            if case == "blank" and i == 1:
                data = page("<p> </p>")
            if case == "empty":
                data = page('<script>script</script><p hidden="">hidden</p>')
            if case == "utf8" and i == 1:
                data = b"<p>\xff</p>"
            if case == "escape" and i == 1:
                href = "%2E%2E/%2E%2E/p.xhtml"
            if case == "missing" and i == 1:
                data = None
            if case in ("markup-at-limit", "markup-limit") and not i:
                size = 4194304 + (case == "markup-limit")
                data = page("<p>River</p>") + b" " * (size - len(page("<p>River</p>")))
            item(f"c{i}", href, XHTML, data)
            attrs = ' properties="rendition:layout-pre-paginated"' if case == "item-fixed" and i == 1 else ""
            spine.append(f'<itemref idref="c{i}"{attrs}/>')
            nav.append(href)
        if case in ("complex", "volume"):
            for i in range(4):
                item(f"plate{i}", f"plate{i}.png", "image/png", image(900, 700, i))
        if case not in ("long", "single", "technical", "complex", "volume"):
            item("map", "map.png", "image/png", image(16, 16, 9))
            item("note", "note.xhtml", XHTML, page('<p id="n">An abandoned meander.</p>'))
            spine.insert(1, '<itemref idref="note" linear="no"/>')
        if case == "cover":
            item("front", "front.png", "image/png", image(300, 450, 5), ' properties="cover-image"')
        if case == "duplicate-entry":
            import warnings
            with warnings.catch_warnings():
                warnings.simplefilter("ignore", UserWarning)
                put("OPS/map.png", b"duplicate")
        if case.startswith("linear-bytes-"):
            spine.clear()
            for i in range(8):
                payload = page("<p>Water</p>")
                item(f"linear{i}", f"linear{i}.xhtml", XHTML, payload.ljust(4194304, b" "))
                spine.append(f'<itemref idref="linear{i}"/>')
            if case == "linear-bytes-limit":
                item("extra", "extra.xhtml", XHTML, b"x")
                spine.append('<itemref idref="extra"/>')
        if case == "all-images":
            spine = ['<itemref idref="map"/>']
        if case == "mixed":
            spine.insert(2, '<itemref idref="map"/>')
        if case == "duplicate":
            spine.append(spine[0])
        if case in ("entry-at-limit", "entry-limit"):
            put("OPS/large.bin", bytes(16777216 + (case == "entry-limit")))
        if case in ("spine-at-limit", "spine-limit"):
            spine.extend(['<itemref idref="note" linear="no"/>'] *
                         (2048 + (case == "spine-limit") - len(spine)))
        if case in ("technical", "protected", "bad-encryption"):
            uri = "OPS/p1.xhtml"
            if case == "technical":
                for i in range(5):
                    item(f"image{i}", f"plate{i}.png", "image/png", image(2048, 1706, i))
                item("font", "book%20face.ttf", "font/ttf", b"unused font placeholder")
                uri = "OPS/book%20face.ttf"
            enc = ('<encryption xmlns="urn:oasis:names:tc:opendocument:xmlns:container">'
                   '<e:EncryptedData xmlns:e="http://www.w3.org/2001/04/xmlenc#">'
                   '<e:EncryptionMethod Algorithm="http://www.idpf.org/2008/embedding"/>'
                   f'<e:CipherData><e:CipherReference URI="{uri}"/></e:CipherData></e:EncryptedData></encryption>')
            put("META-INF/encryption.xml", "" if case == "bad-encryption" else enc)
        if version == 2:
            points = "".join(f'<navPoint id="n{i}" playOrder="{i+1}"><navLabel><text>Part {i+1}</text>'
                             f'</navLabel><content src="{src}"/></navPoint>' for i, src in enumerate(nav))
            item("toc", "toc.ncx", "application/x-dtbncx+xml",
                 '<ncx xmlns="http://www.daisy.org/z3986/2005/ncx/" version="2005-1"><head/>'
                 f'<docTitle><text>River</text></docTitle><navMap>{points}</navMap></ncx>')
        else:
            links = "".join(f'<li><a href="{src}">Part {i+1}</a></li>' for i, src in enumerate(nav))
            item("toc", "nav.xhtml", XHTML, page(f'<nav epub:type="toc"><ol>{links}</ol></nav>'), ' properties="nav"')
        fixed = '<meta property="rendition:layout">pre-paginated</meta>' if case == "fixed" else ""
        if case == "empty-layout":
            fixed = '<meta property="rendition:layout"/><meta property="other">pre-paginated</meta>'
        if case == "fixed-cdata":
            fixed = '<meta property="rendition:layout"><![CDATA[pre-paginated]]></meta>'
        modified = '<meta property="dcterms:modified">2026-01-01T00:00:00Z</meta>' if version == 3 else ""
        toc = ' toc="toc"' if version == 2 else ""
        put("OPS/book.opf", f'<package xmlns="http://www.idpf.org/2007/opf" version="{version}.0" unique-identifier="id">'
            '<metadata xmlns:dc="http://purl.org/dc/elements/1.1/"><dc:title>The Shape of a River</dc:title>'
            f'<dc:identifier id="id">urn:scratch:{case}</dc:identifier><dc:language>en</dc:language>{fixed}{modified}'
            f'</metadata><manifest>{"".join(reversed(manifest))}</manifest><spine{toc}>{"".join(spine)}</spine></package>')
    if case.startswith("count-"):
        with zipfile.ZipFile(path, "a") as archive:
            extra = 8192 + (case == "count-limit") - len(archive.infolist())
            for i in range(extra):
                archive.writestr(zipfile.ZipInfo(f"unused/{i}"), b"")
    if case == "archive-at-limit":
        # Stored entries have fixed 30-byte local and 46-byte central headers.
        names = [f"unused{i}" for i in range(4)]
        spare = 67108864 - path.stat().st_size - sum(76 + 2 * len(name) for name in names)
        with zipfile.ZipFile(path, "a") as archive:
            for name in names:
                n = min(spare, 16777216)
                archive.writestr(zipfile.ZipInfo(name), bytes(n))
                spare -= n
        assert path.stat().st_size == 67108864
    if case == "chapter-crc":
        # Corrupt both checksums identically so only the inflated data check can catch it.
        with zipfile.ZipFile(path) as source:
            offset = source.getinfo("OPS/p1.xhtml").header_offset
            directory = source.start_dir
        raw = bytearray(path.read_bytes())
        central = raw.index(b"OPS/p1.xhtml", directory) - 46
        raw[offset + 14] ^= 1
        raw[central + 16] ^= 1
        path.write_bytes(raw)
    if case == "enhanced":
        raw = bytearray(path.read_bytes())
        raw[6] |= 16
        raw[raw.index(b"PK\x01\x02") + 8] |= 16
        path.write_bytes(raw)
    if case == "truncated":
        path.write_bytes(path.read_bytes()[:20])
    if case == "corrupt":
        raw = bytearray(path.read_bytes())
        offset = raw.index(b"application/epub+zip")
        raw[offset] ^= 1
        path.write_bytes(raw)


if __name__ == "__main__":
    from pathlib import Path
    import sys
    build(Path(sys.argv[1]), sys.argv[2])
