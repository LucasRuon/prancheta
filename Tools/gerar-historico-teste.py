#!/usr/bin/env python3
"""Gera um backup falso da Prancheta com muitos itens, para testar desempenho.

Uso: python3 Tools/gerar-historico-teste.py <saida.zip> [quantidade] [imagem.heic]

Os itens imitam um histórico real: textos de tamanhos variados, links, prints
(com texto de OCR), arquivos, vários apps de origem, datas espalhadas pelos
últimos 350 dias, alguns favoritos, pinboards e itens sensíveis.
"""
import json, os, random, shutil, subprocess, sys, tempfile, uuid
from datetime import datetime, timedelta, timezone

random.seed(42)  # sempre o mesmo histórico, para comparar medições
saida = sys.argv[1]
total = int(sys.argv[2]) if len(sys.argv) > 2 else 15000
imagem = sys.argv[3] if len(sys.argv) > 3 else None

apps = [
    ("com.tinyspeck.slackmacgap", "Slack"), ("com.google.Chrome", "Google Chrome"),
    ("com.apple.Safari", "Safari"), ("com.mitchellh.ghostty", "Ghostty"),
    ("com.microsoft.VSCode", "Code"), ("com.apple.mail", "Mail"), ("com.apple.Notes", "Notas"),
    ("notion.id", "Notion"), ("com.figma.Desktop", "Figma"), ("net.whatsapp.WhatsApp", "WhatsApp"),
    ("company.thebrowser.dia", "Dia"), ("com.apple.finder", "Finder"),
]
palavras = ("pedido cliente proposta reunião contrato orçamento campanha anúncio relatório "
            "pagamento entrega prazo projeto tarefa equipe resultado venda lead site página "
            "erro servidor deploy banco dados acesso senha usuário login teste versão ajuste "
            "imagem vídeo texto revisão aprovado pendente urgente amanhã hoje semana mês").split()
dominios = ["loja.com.br", "github.com", "docs.google.com", "notion.so", "youtube.com",
            "instagram.com", "meta.com", "apple.com", "medium.com", "linkedin.com"]

def frase(n):
    return " ".join(random.choice(palavras) for _ in range(n)).capitalize() + "."

def texto():
    tamanho = random.choices([3, 12, 40, 150, 400], weights=[30, 30, 20, 15, 5])[0]
    linhas = [frase(random.randint(max(2, tamanho // 4), tamanho)) for _ in range(random.randint(1, 4))]
    return "\n".join(linhas)

agora = datetime.now(timezone.utc)
tmp = tempfile.mkdtemp()
raiz = os.path.join(tmp, "Prancheta Backup")
os.makedirs(os.path.join(raiz, "anexos"))

pinboards = [{"id": f"p{i}", "name": nome, "colorHex": cor, "createdAt": agora.isoformat()}
             for i, (nome, cor) in enumerate([("Links úteis", "#FF453A"), ("Clientes", "#0A84FF"),
                                               ("Código", "#32D74B"), ("Respostas prontas", "#BF5AF2"),
                                               ("Prints", "#FF9F0A")])]
itens = []
for i in range(total):
    bundle, nome = random.choice(apps)
    tipo = random.choices(["text", "link", "image", "file"], weights=[70, 15, 10, 5])[0]
    criado = agora - timedelta(seconds=random.randint(0, 350 * 24 * 3600))
    item = {
        "uuid": str(uuid.uuid4()).upper(), "kind": tipo, "text": "", "createdAt": criado.isoformat(),
        "sourceAppBundleID": bundle, "sourceAppName": nome, "isFavorite": random.random() < 0.01,
        "pinboardIDs": [random.choice(pinboards)["id"]] if random.random() < 0.02 else [],
    }
    if tipo == "text":
        item["text"] = texto()
        if random.random() < 0.02:
            item["text"], item["sensitiveKind"] = f"Senha#{random.randint(1000, 9999)}Forte", "password"
    elif tipo == "link":
        item["text"] = f"https://{random.choice(dominios)}/{random.choice(palavras)}/{random.randint(1, 99999)}"
        item["linkTitle"] = frase(6)
    elif tipo == "image" and imagem:
        arquivo = f"anexos/{item['uuid']}-imagem"
        shutil.copyfile(imagem, os.path.join(raiz, arquivo))
        item["imageFile"] = arquivo
        item["ocrText"] = "\n".join(frase(8) for _ in range(random.randint(3, 15)))
    elif tipo == "file":
        item["text"] = f"/Users/teste/Documents/{random.choice(palavras)}-{i}.pdf"
    itens.append(item)

manifest = {"format": "prancheta-backup", "version": 1, "exportedAt": agora.isoformat(),
            "pinboards": pinboards, "items": itens}
with open(os.path.join(raiz, "manifest.json"), "w") as f:
    json.dump(manifest, f, ensure_ascii=False)

if os.path.exists(saida):
    os.remove(saida)
subprocess.run(["ditto", "-c", "-k", "--keepParent", raiz, saida], check=True)
shutil.rmtree(tmp)
print(f"{total} itens → {saida} ({os.path.getsize(saida) // 1024 // 1024} MB)")
