# Seu primeiro Python da trilha. Cada linha está comentada com um paralelo em Bash.
# Roda DENTRO de um container (ver 01b-tokenizer-compare.sh); não precisa de Python no host.

import sys        # módulo da biblioteca padrão para falar com o "sistema" (como $1, stdin, exit code)
import tiktoken   # biblioteca externa (instalada com pip, o "apt" do Python) com tokenizers públicos

# Lista de nomes de tokenizers. [...] é uma lista, como um array Bash: ENCODINGS=("cl100k_base" "o200k_base")
ENCODINGS = ["cl100k_base", "o200k_base"]

# sys.argv é a lista de argumentos da linha de comando; [1] é o primeiro, igual ao $1 do Bash.
arquivo = sys.argv[1]

# "with open(...) as f" abre o arquivo e fecha sozinho ao sair do bloco (como um "exec 3<arquivo" com cleanup).
# f.read().splitlines() lê tudo e quebra por linha, como: mapfile -t textos < arquivo
with open(arquivo, encoding="utf-8") as f:
    textos = [linha for linha in f.read().splitlines() if linha.strip()]  # descarta linhas vazias (grep -v '^$')

# "for x in lista:" é o "for x in "${lista[@]}"; do". Em Python, o bloco é definido pela INDENTAÇÃO, não por do/done.
for nome in ENCODINGS:
    enc = tiktoken.get_encoding(nome)  # carrega o dicionário (baixa na 1ª vez e guarda em cache)

    # print() é o echo. O f"..." é interpolação de variáveis, como "...${nome}..." no Bash.
    print(f"\n### {nome}  (vocabulário: {enc.n_vocab} tokens)")

    for texto in textos:
        ids = enc.encode(texto)                    # texto -> lista de números (IDs dos tokens)
        pedacos = [enc.decode([i]) for i in ids]   # cada ID -> o pedaço de texto que ele representa
        # len() conta elementos, como ${#array[@]}. {:>3} alinha à direita com 3 posições, como printf '%3d'.
        print(f"{len(ids):>3} tok | {texto}")
        # " | ".join(lista) junta os itens com um separador, como: IFS='|'; echo "${pedacos[*]}"
        print("        " + " | ".join(pedacos))
        print(f"        IDs: {ids[:8]}{' ...' if len(ids) > 8 else ''}")  # ids[:8] = 8 primeiros, como ${ids[@]:0:8}
