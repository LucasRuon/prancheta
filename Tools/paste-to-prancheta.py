#!/usr/bin/env python3
"""Convert Paste (Setapp) history into a Prancheta backup.

Usage: python3 Tools/paste-to-prancheta.py <output.zip> [--sem-imagens]

Read the Paste database READ ONLY (working on a copy) and generate a .zip
in Prancheta's "Export Backup…" format. Then import it through the app:
Settings → Data → Import Backup… (or `Prancheta --importar <zip>`).

The .zip contains your history (passwords, screenshots...): keep it outside the repository.

The same rules as app capture (ClipboardMonitor):
  files → text/link → image; text carries RTF/HTML along (up to 5 MB);
  images ≤ 25 MB, compressed to HEIC at "High" quality; sensitive data marked by
  the same SensitiveDetector. Identical items (same type and text) become one,
  with the most recent date, just as Prancheta does when copying again.
UUIDs derive from the Paste identifier: importing twice creates no duplicates.

Paste database structure (Core Data), discovered by inspection:
  ZITEMENTITY is an item; ZITEMDATAENTITY.ZRAWPASTEBOARDITEMS stores pasteboard
  data as [1 marker byte][content]: marker 1 = inline,
  2 = file name in .db_SUPPORT/_EXTERNAL_DATA; content uses
  raw deflate or LZFSE ("bvx2"), containing JSON or binary plist
  {"dataByType": {UTI: bytes}}.
"""
import base64, ctypes, json, os, plistlib, shutil, subprocess, sys, tempfile, uuid, zlib
import sqlite3
from datetime import datetime, timezone
from urllib.parse import unquote, urlparse

PASTE_DIR = os.path.expanduser("~/Library/Application Support/com.wiheads.paste-setapp")
EXTERNAL = os.path.join(PASTE_DIR, ".db_SUPPORT", "_EXTERNAL_DATA")
APPLE_EPOCH = 978307200
MAX_IMAGE = 25 * 1024 * 1024
MAX_RICH = 5 * 1024 * 1024
NAMESPACE = uuid.UUID("6f1c5a52-9b0e-4c1e-8f43-0a7a5d1e3b21")  # fixed: stable UUIDs
TOOLS = os.path.dirname(os.path.abspath(__file__))
APP = os.path.join(TOOLS, "..", "Prancheta", "Services")

# ---------------------------------------------------------------- decoding

_lib = ctypes.CDLL("/usr/lib/libcompression.dylib")
_lib.compression_decode_buffer.restype = ctypes.c_size_t
_lib.compression_decode_buffer.argtypes = [ctypes.c_void_p, ctypes.c_size_t, ctypes.c_char_p,
                                           ctypes.c_size_t, ctypes.c_void_p, ctypes.c_int]
LZFSE = 0x801
LZFSE_MAGIC = (b"bvx2", b"bvxn", b"bvx-", b"bvx1")


def lzfse(data):
    cap = max(len(data) * 64, 1 << 20)
    while True:
        buf = ctypes.create_string_buffer(cap)
        n = _lib.compression_decode_buffer(buf, cap, data, len(data), None, LZFSE)
        if n == 0:
            raise ValueError("Invalid LZFSE")
        if n < cap:
            return buf.raw[:n]
        cap *= 4


def decompress(body):
    if body[:4] in LZFSE_MAGIC:
        return lzfse(body)
    try:
        return zlib.decompress(body, -15)
    except zlib.error:
        return body


def decode_blob(blob):
    flag, body = blob[0], blob[1:]
    if flag == 2:
        with open(os.path.join(EXTERNAL, body.rstrip(b"\0").decode()), "rb") as f:
            body = f.read()
        if body[:1] == b"\x01" and body[1:5] in LZFSE_MAGIC:
            body = body[1:]
    return decompress(body)


def parse_pasteboard(raw):
    """-> list of {UTI: bytes}, one dict per pasteboard item."""
    entries = plistlib.loads(raw) if raw[:6] == b"bplist" else json.loads(raw)
    result = []
    for entry in entries:
        types = {}
        for uti, value in entry.get("dataByType", {}).items():
            types[uti] = value if isinstance(value, bytes) else base64.b64decode(value)
        result.append(types)
    return result


def decode_preview(blob):
    """ZRAWPREVIEW -> dict (JSON or plist) or None."""
    if not blob:
        return None
    try:
        raw = decode_blob(blob) if blob[0] == 2 else blob[1:]
        return plistlib.loads(raw) if raw[:6] == b"bplist" else json.loads(raw)
    except Exception:
        return None


# ------------------------------------------------------------- Prancheta rules

def is_link(text):
    t = text.strip()
    if not t or any(c.isspace() for c in t):
        return False
    u = urlparse(t)
    return u.scheme.lower() in ("http", "https") and bool(u.hostname)


def decode_text(types):
    """Plain text from the pasteboard, in preference order; None if absent."""
    for uti, enc in (("public.utf8-plain-text", "utf-8"), ("public.utf16-external-plain-text", "utf-16"),
                     ("public.utf16-plain-text", "utf-16"), ("public.text", "utf-8"),
                     ("public.url", "utf-8")):
        data = types.get(uti)
        if not data:
            continue
        try:
            text = data.decode(enc)
        except UnicodeDecodeError:
            text = data.decode(enc, errors="ignore")
        text = text.rstrip("\0")
        if text.strip():
            return text
    return None


def file_paths(pasteboard_items):
    paths = []
    for types in pasteboard_items:
        data = types.get("public.file-url")
        if data:
            url = data.decode("utf-8", errors="ignore").rstrip("\0").strip()
            if url.startswith("file://"):
                paths.append(unquote(urlparse(url).path))
    return paths


def image_bytes(types):
    for uti in ("public.png", "public.tiff", "public.jpeg", "public.heic", "public.heif"):
        if types.get(uti):
            return types[uti]
    return None


def classify(paste_type, items):
    """Same order as the app: files, text, image. -> (kind, text, image, rtf, html)"""
    first = items[0] if items else {}
    # An item Paste shows as an image, without text: keep it as an image.
    paths = file_paths(items)
    img = image_bytes(first)
    text = decode_text(first)
    if paste_type == 1 and img and not paths:
        return ("image", "", img, None, None)
    if paths:
        return ("file", "\n".join(paths), None, None, None)
    if text is not None:
        rtf, html = first.get("public.rtf"), first.get("public.html")
        rtf = rtf if rtf and len(rtf) <= MAX_RICH else None
        html = html if html and len(html) <= MAX_RICH else None
        return ("link" if is_link(text) else "text", text, None, rtf, html)
    if img:
        return ("image", "", img, None, None)
    return None


def iso(ts):
    d = datetime.fromtimestamp(ts + APPLE_EPOCH, tz=timezone.utc)
    return d.strftime("%Y-%m-%dT%H:%M:%S.") + f"{d.microsecond // 1000:03d}Z"


def run_helper(binary, *args, stdin=None):
    out = subprocess.run([binary, *args], input=stdin, capture_output=True, check=True)
    return out.stdout


# --------------------------------------------------------------------- main

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    with_images = "--sem-imagens" not in sys.argv
    if not args:
        sys.exit(__doc__)
    output = os.path.abspath(args[0])

    work = tempfile.mkdtemp(prefix="paste-to-prancheta-")
    try:
        # 1. Database copy (the original is untouched).
        db_copy = os.path.join(work, "db.sqlite")
        for suffix in ("", "-wal", "-shm"):
            src = os.path.join(PASTE_DIR, "db.sqlite" + suffix)
            if os.path.exists(src):
                shutil.copy(src, db_copy + suffix)
        db = sqlite3.connect(f"file:{db_copy}?mode=ro", uri=True)

        # 2. Swift helper (the same rules as the app).
        helper = os.path.join(work, "paste-helper")
        main_swift = os.path.join(work, "main.swift")  # top-level code requires this name
        shutil.copy(os.path.join(TOOLS, "paste-helper.swift"), main_swift)
        build = subprocess.run(["xcrun", "swiftc", "-O",
                                os.path.join(APP, "SensitiveDetector.swift"),
                                os.path.join(APP, "ImageCompressor.swift"),
                                main_swift, "-o", helper], capture_output=True, text=True)
        if build.returncode != 0:
            sys.exit("Failed to compile the helper:\n" + build.stderr)

        apps = {pk: (bundle, name) for pk, bundle, name in
                db.execute("select Z_PK, ZBUNDLEIDENTIFIER, ZNAME from ZAPPLICATIONENTITY")}
        lists = {pk: (kind, name) for pk, kind, name in
                 db.execute("select Z_PK, ZRAWTYPE, ZNAME from ZLISTENTITY")}
        pin_ids = {}  # list Z_PK -> manifest id
        pinboards = []
        for pk, (kind, name) in sorted(lists.items()):
            if kind == 2:  # 1 = the clipboard itself; 2 = pinboard
                pin_ids[pk] = f"p{len(pinboards)}"
                created = db.execute("select ZCREATEDAT from ZLISTENTITY where Z_PK=?", (pk,)).fetchone()[0]
                colors = ["#FF453A", "#FF9F0A", "#FFD60A", "#32D74B", "#64D2FF", "#0A84FF", "#BF5AF2", "#FF375F", "#8E8E93"]
                pinboards.append({"id": pin_ids[pk], "name": name or "Paste", "colorHex": colors[(len(pinboards) + 4) % 9],
                                  "createdAt": iso(created)})

        # 3. Items, oldest to newest.
        rows = db.execute("""
            select i.Z_PK, i.ZIDENTIFIER, i.ZRAWTYPE, i.ZTITLE, i.ZRAWPREVIEW, i.ZSOURCEAPPLICATION, i.ZLIST,
                   coalesce(i.ZTIMESTAMP, i.ZCREATEDAT), d.ZRAWPASTEBOARDITEMS
            from ZITEMENTITY i left join ZITEMDATAENTITY d on d.ZITEM = i.Z_PK
            order by coalesce(i.ZTIMESTAMP, i.ZCREATEDAT), i.Z_PK""").fetchall()

        skipped = {"no data": 0, "unreadable": 0, "no useful content": 0, "image > 25 MB": 0, "images excluded (--sem-imagens)": 0}
        merged = 0
        records = []   # in order; duplicate text is merged
        by_key = {}
        for pk, ident, ptype, title, preview, app_pk, list_pk, ts, blob in rows:
            if blob is None:
                skipped["no data"] += 1
                continue
            try:
                items = parse_pasteboard(decode_blob(blob))
                result = classify(ptype, items)
            except Exception:
                skipped["unreadable"] += 1
                continue
            if result is None:
                skipped["no useful content"] += 1
                continue
            kind, text, image, rtf, html = result
            if kind == "image":
                if not with_images:
                    skipped["images excluded (--sem-imagens)"] += 1
                    continue
                if len(image) > MAX_IMAGE:
                    skipped["image > 25 MB"] += 1
                    continue
            bundle, app_name = apps.get(app_pk, (None, None))
            link_title = None
            if kind == "link":
                info = decode_preview(preview) or {}
                link_title = info.get("urlName") or None
            record = {
                "uuid": str(uuid.uuid5(NAMESPACE, ident or str(pk))), "kind": kind, "text": text,
                "title": title or None, "createdAt": iso(ts), "sourceAppBundleID": bundle,
                "sourceAppName": app_name, "isFavorite": False,
                "pinboardIDs": [pin_ids[list_pk]] if list_pk in pin_ids else [],
                "linkTitle": link_title, "ocrText": None, "sensitiveKind": None,
                "_image": image, "_rtf": rtf, "_html": html,
            }
            key = (kind, text) if kind != "image" else None
            if key in by_key:           # copied again: keep the newest
                old = by_key[key]
                record["pinboardIDs"] = sorted(set(record["pinboardIDs"]) | set(old["pinboardIDs"]))
                record["title"] = record["title"] or old["title"]
                record["_rtf"] = record["_rtf"] or old["_rtf"]
                record["_html"] = record["_html"] or old["_html"]
                records[records.index(old)] = record
                merged += 1
            else:
                records.append(record)
            if key is not None:
                by_key[key] = record

        # 4. Sensitive data (the app's SensitiveDetector).
        texts = [r["text"] if r["kind"] in ("text", "link") else "" for r in records]
        kinds = json.loads(run_helper(helper, "sensivel", stdin=json.dumps(texts).encode()))
        for record, kind in zip(records, kinds):
            record["sensitiveKind"] = kind

        # 5. Attachments and manifest.
        root = os.path.join(work, "Prancheta Backup")
        attach = os.path.join(root, "anexos")
        os.makedirs(attach)
        for r in records:
            for field, suffix, name in (("_image", "imagem", "imageFile"), ("_rtf", "formatacao.rtf", "rtfFile"),
                                        ("_html", "formatacao.html", "htmlFile")):
                data = r.pop(field)
                if data:
                    relative = f"anexos/{r['uuid'].upper()}-{suffix}"
                    with open(os.path.join(root, relative), "wb") as f:
                        f.write(data)
                    r[name] = relative
                else:
                    r[name] = None
            r["linkImageFile"] = None

        stats = {}
        if with_images:
            raw = run_helper(helper, "heic", attach)
            stats = json.loads(raw)  # compression applies to all attachments; only images become HEIC
        # (RTF/HTML do not decode as images and remain unchanged.)

        manifest = {"format": "prancheta-backup", "version": 1, "exportedAt": iso(datetime.now(timezone.utc).timestamp() - APPLE_EPOCH),
                    "pinboards": pinboards, "items": records}
        with open(os.path.join(root, "manifest.json"), "w", encoding="utf-8") as f:
            json.dump(manifest, f, ensure_ascii=False, indent=1, sort_keys=True)
        if os.path.exists(output):
            os.remove(output)
        subprocess.run(["ditto", "-c", "-k", "--sequesterRsrc", "--keepParent", root, output], check=True)
        os.chmod(output, 0o600)

        by_kind = {}
        for r in records:
            by_kind[r["kind"]] = by_kind.get(r["kind"], 0) + 1
        sensitive = sum(1 for r in records if r["sensitiveKind"])
        print(f"Items read from Paste: {len(rows)}")
        print(f"Items in backup: {len(records)}  {by_kind}")
        print(f"Duplicate items merged: {merged}  |  pinboards: {[p['name'] for p in pinboards]}")
        print(f"Marked as sensitive: {sensitive}")
        print(f"Skipped: { {k: v for k, v in skipped.items() if v} }")
        if stats:
            print(f"Attachments: {stats['arquivos']}, {stats['convertidos']} compressed to HEIC "
                  f"({stats['antes'] / 1e6:.0f} MB → {stats['depois'] / 1e6:.0f} MB)")
        print(f"Backup: {output} ({os.path.getsize(output) / 1e6:.0f} MB)")
    finally:
        shutil.rmtree(work, ignore_errors=True)


if __name__ == "__main__":
    main()
