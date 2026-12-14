#!/usr/bin/env python3
"""Gera um backup de demonstração da Prancheta, com exemplos neutros, para as
imagens do README.

Uso: python3 Tools/demo-historico.py <saida.zip> <imagem.heic> <previa-link.heic>
"""
import json, os, shutil, subprocess, sys, tempfile, uuid
from datetime import datetime, timedelta, timezone

saida, imagem, previa = sys.argv[1], sys.argv[2], sys.argv[3]
agora = datetime.now(timezone.utc)
tmp = tempfile.mkdtemp()
raiz = os.path.join(tmp, "Prancheta Backup")
os.makedirs(os.path.join(raiz, "anexos"))

pinboards = [
    {"id": "p0", "name": "Links úteis", "colorHex": "#FF453A", "createdAt": agora.isoformat()},
    {"id": "p1", "name": "Trabalho", "colorHex": "#0A84FF", "createdAt": agora.isoformat()},
]

def anexo(origem, sufixo, ident):
    nome = f"anexos/{ident}-{sufixo}"
    shutil.copyfile(origem, os.path.join(raiz, nome))
    return nome

# (minutos atrás, app, nome, tipo, texto, extras)
exemplos = [
    (0.3, "com.apple.Notes", "Notas", "text",
     "Reunião com a equipe às 15h: revisar a proposta do cliente e alinhar o cronograma de entregas da próxima semana.", {"pin": ["p1"]}),
    (2, "com.apple.Safari", "Safari", "link", "https://www.apple.com/br/macbook-air/",
     {"linkTitle": "MacBook Air de 13 e 15 polegadas", "preview": True, "pin": ["p0"]}),
    (4, "com.apple.Photos", "Fotos", "image", "", {"image": True,
     "ocr": "Festival de Verão\nSábado, 18h\nEntrada gratuita"}),
    (7, "com.apple.dt.Xcode", "Xcode", "text",
     "func colar(_ item: ClipItem) {\n    PasteService.copy(item)\n    hide(animated: false)\n}", {}),
    (11, "com.apple.Safari", "Safari", "text", "Verao#Seguro2026", {"sensitive": "password"}),
    (15, "com.apple.MobileSMS", "Mensagens", "text", "Chego em 10 minutos! Pode ir pedindo o café ☕️", {"fav": True}),
    (22, "com.apple.Terminal", "Terminal", "text", "git commit -m \"Prancheta 1.1\" && git push", {}),
    (31, "com.apple.mail", "Mail", "text",
     "Olá! Segue em anexo o orçamento revisado. Qualquer dúvida, fico à disposição.\n\nAbraço,\nEquipe Prancheta", {"pin": ["p1"], "title": "Resposta de orçamento"}),
    (46, "com.apple.iCal", "Calendário", "text", "Lançamento da versão 1.1, quinta-feira às 10h", {}),
    (63, "company.thebrowser.dia", "Dia", "link", "https://developer.apple.com/swiftui/",
     {"linkTitle": "SwiftUI | Apple Developer", "pin": ["p0"]}),
]

itens = []
for minutos, bundle, nome, tipo, texto, extras in exemplos:
    ident = str(uuid.uuid4()).upper()
    item = {
        "uuid": ident, "kind": tipo, "text": texto,
        "createdAt": (agora - timedelta(minutes=minutos)).isoformat(),
        "sourceAppBundleID": bundle, "sourceAppName": nome,
        "isFavorite": extras.get("fav", False), "pinboardIDs": extras.get("pin", []),
    }
    if "title" in extras: item["title"] = extras["title"]
    if "linkTitle" in extras: item["linkTitle"] = extras["linkTitle"]
    if extras.get("preview"): item["linkImageFile"] = anexo(previa, "previa-link", ident)
    if extras.get("image"): item["imageFile"] = anexo(imagem, "imagem", ident)
    if "ocr" in extras: item["ocrText"] = extras["ocr"]
    if "sensitive" in extras: item["sensitiveKind"] = extras["sensitive"]
    itens.append(item)

manifest = {"format": "prancheta-backup", "version": 1, "exportedAt": agora.isoformat(),
            "pinboards": pinboards, "items": itens}
with open(os.path.join(raiz, "manifest.json"), "w") as f:
    json.dump(manifest, f, ensure_ascii=False)
if os.path.exists(saida):
    os.remove(saida)
subprocess.run(["ditto", "-c", "-k", "--keepParent", raiz, saida], check=True)
shutil.rmtree(tmp)
print(f"{len(itens)} itens de demonstração → {saida}")
