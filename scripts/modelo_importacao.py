#!/usr/bin/env python3
"""Gera o modelo de importação do StockLar e o ficheiro com dados de teste.

    python3 scripts/modelo_importacao.py

Escreve:
  assets/modelos/modelo_importacao.xlsx      (vazio; é o que a app descarrega)
  docs/exemplos/dados_teste_importacao.xlsx  (um lar típico, para experimentar)

Precisa de openpyxl (pip install openpyxl).
"""

from pathlib import Path

from openpyxl import Workbook
from openpyxl.styles import Alignment, Font, PatternFill
from openpyxl.worksheet.datavalidation import DataValidation

RAIZ = Path(__file__).resolve().parent.parent
LINHAS_VALIDADAS = 3001  # a app aceita até 3000 linhas de dados

AZUL = PatternFill("solid", fgColor="1F4E8C")
BRANCO = Font(bold=True, color="FFFFFF")

ALERGENIOS = [
    "Glúten", "Crustáceos", "Ovos", "Peixes", "Amendoins", "Soja", "Leite",
    "Frutos de casca rija", "Aipo", "Mostarda", "Sementes de sésamo", "Sulfitos",
    "Tremoço", "Moluscos",
]

FOLHAS = {
    "Armazéns": (["Nome"], [30]),
    "Produtos": (
        ["Nome", "Categoria", "Unidade", "Stock mínimo", "Alergénios", "Embalagem", "Unidades por embalagem"],
        [34, 18, 10, 14, 30, 20, 24],
    ),
    "Pratos": (["Prato", "Tipo", "Produto", "Quantidade por pessoa", "Unidade"], [40, 12, 34, 22, 10]),
    "Menus": (["Menu", "Prato"], [24, 40]),
}

INSTRUCOES = [
    ("Importar o catálogo para o StockLar", True),
    ("", False),
    ("Preencha as folhas Armazéns, Produtos, Pratos e Menus e importe o ficheiro em", False),
    ("Definições → Importar de Excel (só a Administração). Antes de gravar, a app mostra um", False),
    ("resumo e os erros linha a linha. Com algum erro, nada é gravado.", False),
    ("As folhas que não quiser usar podem ficar vazias. Não mude os cabeçalhos (linha 1).", False),
    ("", False),
    ("Regras", True),
    ("• Um nome que já existe na instituição é atualizado (não se duplica). Maiúsculas não contam.", False),
    ("• A importação nunca apaga nem desativa nada.", False),
    ("• Produtos e pratos usados noutras folhas podem estar neste ficheiro ou já existir na app.", False),
    ("", False),
    ("Armazéns", True),
    ("• Nome. Um armazém que já existe fica como está.", False),
    ("", False),
    ("Produtos", True),
    ("• Unidade: kg, L ou un (é a unidade base do produto).", False),
    ("• Stock mínimo: na unidade base, opcional.", False),
    ("• Alergénios: nomes separados por vírgula, por exemplo «Glúten, Leite». Num produto que já", False),
    ("  existe, a célula vazia deixa os alergénios como estão; para os tirar todos escreva «Nenhum».", False),
    ("• Embalagem e Unidades por embalagem: por exemplo «Caixa 12 un» e 12, ou «Pacote 500 g» e 0,5", False),
    ("  num produto em kg. Para mais de uma embalagem, repita o nome do produto numa linha nova", False),
    ("  só com a Embalagem e as Unidades por embalagem.", False),
    ("• Num produto que já existe: categoria, stock mínimo e alergénios escritos passam a ser os do ficheiro;", False),
    ("  as embalagens do ficheiro acrescentam-se ou mudam de unidades; as outras ficam.", False),
    ("", False),
    ("Pratos", True),
    ("• Uma linha por ingrediente. O Tipo (Sopa, Prato, Sobremesa ou Outro) basta na primeira linha.", False),
    ("• Quantidade por pessoa e Unidade: g ou kg (produtos em kg), ml ou L (produtos em L), un.", False),
    ("• Num prato que já existe, a ficha técnica passa a ser a do ficheiro.", False),
    ("", False),
    ("Menus", True),
    ("• Uma linha por prato, pela ordem em que aparecem no menu.", False),
    ("• Num menu que já existe, a lista de pratos passa a ser a do ficheiro.", False),
    ("", False),
    ("Alergénios que a app conhece", True),
    ("; ".join(ALERGENIOS), False),
]

# ---------------------------------------------------------------- dados de teste

ARMAZENS = [["Armazém Geral"], ["Cozinha"], ["Câmara frigorífica"]]

# Nome, Categoria, Unidade, Stock mínimo, Alergénios, [(Embalagem, Unidades), …]
PRODUTOS = [
    ("Arroz carolino", "Mercearia", "kg", 20, "", [("Pacote 1 kg", 1), ("Saco 5 kg", 5)]),
    ("Massa esparguete", "Mercearia", "kg", 10, "Glúten", [("Pacote 500 g", 0.5)]),
    ("Massa cotovelinhos", "Mercearia", "kg", 5, "Glúten", [("Pacote 500 g", 0.5)]),
    ("Farinha de trigo", "Mercearia", "kg", 5, "Glúten", [("Pacote 1 kg", 1)]),
    ("Flocos de aveia", "Mercearia", "kg", 2, "Glúten", [("Pacote 500 g", 0.5)]),
    ("Bolacha Maria", "Mercearia", "kg", 3, "Glúten, Leite, Soja", [("Pacote 800 g", 0.8)]),
    ("Açúcar", "Mercearia", "kg", 10, "", [("Pacote 1 kg", 1)]),
    ("Sal", "Mercearia", "kg", 2, "", [("Pacote 1 kg", 1)]),
    ("Azeite", "Mercearia", "L", 10, "", [("Garrafa 1 L", 1), ("Garrafão 5 L", 5)]),
    ("Óleo alimentar", "Mercearia", "L", 5, "", [("Garrafa 1 L", 1)]),
    ("Grão-de-bico cozido", "Mercearia", "kg", 5, "", [("Lata 845 g", 0.845)]),
    ("Feijão encarnado cozido", "Mercearia", "kg", 5, "", [("Lata 845 g", 0.845)]),
    ("Tomate pelado", "Mercearia", "kg", 5, "", [("Lata 400 g", 0.4)]),
    ("Canela em pó", "Mercearia", "kg", 0.1, "", [("Frasco 50 g", 0.05)]),
    ("Louro", "Mercearia", "kg", None, "", []),
    ("Marmelada", "Mercearia", "kg", 2, "", [("Embalagem 500 g", 0.5)]),
    ("Leite meio-gordo", "Laticínios e ovos", "L", 30, "Leite", [("Pacote 1 L", 1), ("Caixa 6 L", 6)]),
    ("Leite sem lactose", "Laticínios e ovos", "L", 10, "Leite", [("Pacote 1 L", 1)]),
    ("Bebida de soja", "Laticínios e ovos", "L", 5, "Soja", [("Pacote 1 L", 1)]),
    ("Iogurte natural", "Laticínios e ovos", "un", 24, "Leite", [("Pack 4 un", 4)]),
    ("Iogurte natural sem lactose", "Laticínios e ovos", "un", 12, "Leite", [("Pack 4 un", 4)]),
    ("Manteiga", "Laticínios e ovos", "kg", 1, "Leite", [("Embalagem 250 g", 0.25)]),
    ("Natas", "Laticínios e ovos", "L", 2, "Leite", [("Pacote 200 ml", 0.2)]),
    ("Queijo flamengo fatiado", "Laticínios e ovos", "kg", 1, "Leite", [("Embalagem 500 g", 0.5)]),
    ("Ovos", "Laticínios e ovos", "un", 60, "Ovos", [("Caixa 12 un", 12), ("Tabuleiro 30 un", 30)]),
    ("Peito de frango", "Carne", "kg", 10, "", []),
    ("Carne de vaca para estufar", "Carne", "kg", 5, "", []),
    ("Carne picada de vaca", "Carne", "kg", 5, "", []),
    ("Lombo de porco", "Carne", "kg", 5, "", []),
    ("Pescada (filetes congelados)", "Peixe", "kg", 10, "Peixes", [("Caixa 5 kg", 5)]),
    ("Bacalhau (lombos demolhados)", "Peixe", "kg", 5, "Peixes", [("Caixa 1 kg", 1)]),
    ("Espinafres congelados", "Congelados", "kg", 3, "", [("Saco 1 kg", 1)]),
    ("Brócolos congelados", "Congelados", "kg", 3, "", [("Saco 1 kg", 1)]),
    ("Ervilhas congeladas", "Congelados", "kg", 3, "", [("Saco 1 kg", 1)]),
    ("Batata", "Frescos", "kg", 30, "", [("Saco 10 kg", 10)]),
    ("Cenoura", "Frescos", "kg", 10, "", [("Saco 5 kg", 5)]),
    ("Cebola", "Frescos", "kg", 10, "", [("Saco 5 kg", 5)]),
    ("Alho", "Frescos", "kg", 1, "", []),
    ("Courgette", "Frescos", "kg", 5, "", []),
    ("Abóbora", "Frescos", "kg", 5, "", []),
    ("Feijão-verde", "Frescos", "kg", 5, "", []),
    ("Alho-francês", "Frescos", "kg", 3, "", []),
    ("Aipo", "Frescos", "kg", 1, "Aipo", []),
    ("Tomate", "Frescos", "kg", 5, "", []),
    ("Alface", "Frescos", "un", 10, "", []),
    ("Maçã", "Fruta", "kg", 10, "", []),
    ("Pera", "Fruta", "kg", 5, "", []),
    ("Banana", "Fruta", "kg", 10, "", []),
    ("Laranja", "Fruta", "kg", 10, "", []),
]

# Prato, Tipo, [(Produto, Quantidade por pessoa, Unidade), …]
PRATOS = [
    ("Sopa de legumes", "Sopa", [
        ("Batata", 80, "g"), ("Cenoura", 40, "g"), ("Cebola", 20, "g"), ("Courgette", 40, "g"),
        ("Abóbora", 40, "g"), ("Azeite", 5, "ml"), ("Sal", 1, "g")]),
    ("Creme de cenoura", "Sopa", [
        ("Cenoura", 100, "g"), ("Batata", 50, "g"), ("Cebola", 20, "g"), ("Aipo", 10, "g"),
        ("Azeite", 5, "ml"), ("Sal", 1, "g")]),
    ("Sopa de feijão-verde", "Sopa", [
        ("Batata", 80, "g"), ("Feijão-verde", 50, "g"), ("Cenoura", 20, "g"), ("Cebola", 20, "g"),
        ("Azeite", 5, "ml"), ("Sal", 1, "g")]),
    ("Frango estufado com arroz", "Prato", [
        ("Peito de frango", 120, "g"), ("Arroz carolino", 70, "g"), ("Tomate pelado", 30, "g"),
        ("Cebola", 20, "g"), ("Alho", 3, "g"), ("Louro", 0.2, "g"), ("Azeite", 10, "ml"), ("Sal", 1, "g")]),
    ("Pescada cozida com batata e brócolos", "Prato", [
        ("Pescada (filetes congelados)", 150, "g"), ("Batata", 150, "g"), ("Brócolos congelados", 80, "g"),
        ("Azeite", 10, "ml"), ("Sal", 1, "g")]),
    ("Esparguete à bolonhesa", "Prato", [
        ("Massa esparguete", 80, "g"), ("Carne picada de vaca", 100, "g"), ("Tomate pelado", 50, "g"),
        ("Cebola", 20, "g"), ("Alho", 3, "g"), ("Azeite", 10, "ml"), ("Sal", 1, "g")]),
    ("Bacalhau com grão", "Prato", [
        ("Bacalhau (lombos demolhados)", 130, "g"), ("Grão-de-bico cozido", 100, "g"), ("Batata", 120, "g"),
        ("Ovos", 1, "un"), ("Azeite", 15, "ml"), ("Alho", 3, "g")]),
    ("Carne estufada com puré", "Prato", [
        ("Carne de vaca para estufar", 110, "g"), ("Batata", 180, "g"), ("Leite meio-gordo", 30, "ml"),
        ("Manteiga", 5, "g"), ("Cenoura", 30, "g"), ("Cebola", 20, "g"), ("Sal", 1, "g")]),
    ("Peixe cozido com puré e espinafres", "Prato", [
        ("Pescada (filetes congelados)", 140, "g"), ("Batata", 180, "g"), ("Leite meio-gordo", 30, "ml"),
        ("Manteiga", 5, "g"), ("Espinafres congelados", 60, "g"), ("Sal", 1, "g")]),
    ("Arroz doce", "Sobremesa", [
        ("Arroz carolino", 30, "g"), ("Leite meio-gordo", 150, "ml"), ("Açúcar", 20, "g"),
        ("Ovos", 0.25, "un"), ("Canela em pó", 0.5, "g")]),
    ("Fruta da época (maçã)", "Sobremesa", [("Maçã", 150, "g")]),
    ("Iogurte natural", "Sobremesa", [("Iogurte natural", 1, "un")]),
]

MENUS = [
    ("Normal", ["Sopa de legumes", "Frango estufado com arroz", "Arroz doce"]),
    ("Dieta mole", ["Creme de cenoura", "Carne estufada com puré", "Iogurte natural"]),
    ("Sem lactose", ["Sopa de feijão-verde", "Bacalhau com grão", "Fruta da época (maçã)"]),
    ("Diabético", ["Sopa de legumes", "Pescada cozida com batata e brócolos", "Fruta da época (maçã)"]),
]


def linhas_produtos():
    for nome, categoria, unidade, minimo, alergenios, embalagens in PRODUTOS:
        primeira = embalagens[0] if embalagens else (None, None)
        yield [nome, categoria, unidade, minimo, alergenios or None, primeira[0], primeira[1]]
        for designacao, fator in embalagens[1:]:
            yield [nome, None, None, None, None, designacao, fator]


def linhas_pratos():
    for nome, tipo, ingredientes in PRATOS:
        for i, (produto, quantidade, unidade) in enumerate(ingredientes):
            yield [nome, tipo if i == 0 else None, produto, quantidade, unidade]


def linhas_menus():
    for nome, pratos in MENUS:
        for prato in pratos:
            yield [nome, prato]


# ---------------------------------------------------------------- livro


def criar_livro(dados):
    livro = Workbook()
    instrucoes = livro.active
    instrucoes.title = "Instruções"
    instrucoes.column_dimensions["A"].width = 100
    for i, (texto, titulo) in enumerate(INSTRUCOES, start=1):
        celula = instrucoes.cell(row=i, column=1, value=texto or None)
        if titulo:
            celula.font = Font(bold=True, size=14 if i == 1 else 12)

    for nome, (cabecalhos, larguras) in FOLHAS.items():
        folha = livro.create_sheet(nome)
        folha.append(cabecalhos)
        for c, (cab, largura) in enumerate(zip(cabecalhos, larguras), start=1):
            celula = folha.cell(row=1, column=c)
            celula.font = BRANCO
            celula.fill = AZUL
            celula.alignment = Alignment(vertical="center")
            folha.column_dimensions[celula.column_letter].width = largura
        folha.freeze_panes = "A2"
        for linha in dados.get(nome, []):
            folha.append(linha)

    def lista(folha, coluna, valores, mensagem):
        v = DataValidation(type="list", formula1=f'"{",".join(valores)}"', allow_blank=True,
                           showErrorMessage=True, errorTitle="Valor inválido", error=mensagem)
        folha.add_data_validation(v)
        v.add(f"{coluna}2:{coluna}{LINHAS_VALIDADAS}")

    lista(livro["Produtos"], "C", ["kg", "L", "un"], "Use kg, L ou un.")
    lista(livro["Pratos"], "B", ["Sopa", "Prato", "Sobremesa", "Outro"], "Use Sopa, Prato, Sobremesa ou Outro.")
    lista(livro["Pratos"], "E", ["g", "kg", "ml", "L", "un"], "Use g, kg, ml, L ou un.")
    return livro


def guardar(livro, caminho):
    caminho.parent.mkdir(parents=True, exist_ok=True)
    livro.save(caminho)
    print(f"escrito {caminho.relative_to(RAIZ)}")


if __name__ == "__main__":
    guardar(criar_livro({}), RAIZ / "assets/modelos/modelo_importacao.xlsx")
    guardar(
        criar_livro({
            "Armazéns": ARMAZENS,
            "Produtos": list(linhas_produtos()),
            "Pratos": list(linhas_pratos()),
            "Menus": list(linhas_menus()),
        }),
        RAIZ / "docs/exemplos/dados_teste_importacao.xlsx",
    )
