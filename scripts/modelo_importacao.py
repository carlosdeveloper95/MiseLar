#!/usr/bin/env python3
"""Gera o modelo de importação do StockLar e o ficheiro com dados de teste.

    python3 scripts/modelo_importacao.py

Escreve:
  assets/modelos/modelo_importacao.xlsx      (vazio; é o que a app descarrega)
  docs/exemplos/dados_teste_importacao.xlsx  (um lar de teste completo, com stock)

As validades do stock de teste contam a partir do dia em que se corre o script
(há lotes a caducar nos próximos dias): volte a gerar para ter datas frescas.

Precisa de openpyxl (pip install openpyxl).
"""

from datetime import date, timedelta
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
    "Stock": (
        ["Armazém", "Produto", "Quantidade", "Embalagem", "Validade", "Lote", "Preço"],
        [24, 34, 12, 20, 14, 14, 10],
    ),
}

INSTRUCOES = [
    ("Importar o catálogo para o StockLar", True),
    ("", False),
    ("Preencha as folhas Armazéns, Produtos, Pratos, Menus e Stock e importe o ficheiro em", False),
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
    ("Stock", True),
    ("• Uma linha por lote: o que está hoje em cada armazém. Entra como uma receção de compra por", False),
    ("  armazém, com a data de hoje e o fornecedor «Stock inicial».", False),
    ("• Armazém e Produto: o nome, como nas outras folhas ou como já está na app.", False),
    ("• Quantidade: em embalagens, se escrever a Embalagem (tem de existir no produto); sem Embalagem,", False),
    ("  na unidade base do produto (kg, L ou un).", False),
    ("• Validade: data (dd/mm/aaaa), opcional. Lote: o código do lote, opcional (sem ele a app cria um).", False),
    ("• Preço: por embalagem (ou por unidade base, sem Embalagem), opcional; serve para os custos.", False),
    ("• O stock soma ao que já existe: importar o mesmo ficheiro duas vezes duplica o stock.", False),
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


# Armazém, Produto, Quantidade, Embalagem, Validade (dias a partir de hoje; None = sem validade),
# Lote, Preço (por embalagem ou por unidade base). Há lotes a caducar nos próximos 5 dias, um já
# caducado e produtos abaixo do stock mínimo, para experimentar os alertas e os abates.
G, C, F = "Armazém Geral", "Cozinha", "Câmara frigorífica"
STOCK = [
    (G, "Arroz carolino", 10, "Saco 5 kg", 240, "AR2611", 4.95),
    (G, "Arroz carolino", 6, "Pacote 1 kg", 200, None, 1.15),
    (G, "Massa esparguete", 20, "Pacote 500 g", 300, None, 0.79),
    (G, "Massa cotovelinhos", 6, "Pacote 500 g", 280, None, 0.79),
    (G, "Farinha de trigo", 8, "Pacote 1 kg", 180, None, 0.69),
    (G, "Flocos de aveia", 4, "Pacote 500 g", 150, None, 1.29),
    (G, "Bolacha Maria", 10, "Pacote 800 g", 120, None, 1.89),
    (G, "Açúcar", 15, "Pacote 1 kg", None, None, 0.99),
    (G, "Sal", 5, "Pacote 1 kg", None, None, 0.35),
    (G, "Azeite", 1, "Garrafão 5 L", 360, "AZ-0925", 32.50),
    (G, "Óleo alimentar", 6, "Garrafa 1 L", 270, None, 1.79),
    (G, "Grão-de-bico cozido", 12, "Lata 845 g", 500, None, 0.89),
    (G, "Feijão encarnado cozido", 12, "Lata 845 g", 500, None, 0.85),
    (G, "Tomate pelado", 24, "Lata 400 g", 420, None, 0.65),
    (G, "Canela em pó", 2, "Frasco 50 g", 365, None, 1.49),
    (G, "Louro", 0.05, None, 365, None, 12.00),
    (G, "Marmelada", 4, "Embalagem 500 g", 4, None, 1.59),
    (G, "Leite meio-gordo", 6, "Caixa 6 L", 60, "LT-1203", 4.74),
    (G, "Leite sem lactose", 4, "Pacote 1 L", 45, None, 0.99),
    (G, "Bebida de soja", 3, "Pacote 1 L", 2, None, 1.39),
    (G, "Batata", 2, "Saco 10 kg", 20, None, 6.90),
    (G, "Cebola", 3, "Saco 5 kg", 30, None, 3.20),
    (G, "Alho", 1.5, None, 60, None, 4.20),
    (F, "Iogurte natural", 6, "Pack 4 un", 3, "IO-77", 1.20),
    (F, "Iogurte natural", 1, "Pack 4 un", -1, "IO-70", 1.20),
    (F, "Iogurte natural sem lactose", 2, "Pack 4 un", 12, None, 1.80),
    (F, "Manteiga", 4, "Embalagem 250 g", 40, None, 2.19),
    (F, "Natas", 10, "Pacote 200 ml", 5, None, 0.59),
    (F, "Queijo flamengo fatiado", 2, "Embalagem 500 g", 1, None, 3.99),
    (F, "Ovos", 2, "Tabuleiro 30 un", 14, "OV-50", 5.40),
    (F, "Peito de frango", 12, None, 4, None, 5.49),
    (F, "Carne de vaca para estufar", 6, None, 6, None, 8.90),
    (F, "Carne picada de vaca", 3, None, 2, None, 7.50),
    (F, "Lombo de porco", 5, None, 5, None, 5.99),
    (F, "Pescada (filetes congelados)", 2, "Caixa 5 kg", 150, "PE-0311", 27.50),
    (F, "Bacalhau (lombos demolhados)", 6, "Caixa 1 kg", 90, None, 12.90),
    (F, "Espinafres congelados", 5, "Saco 1 kg", 200, None, 1.49),
    (F, "Brócolos congelados", 5, "Saco 1 kg", 200, None, 1.69),
    (F, "Ervilhas congeladas", 2, "Saco 1 kg", 200, None, 1.39),
    (F, "Cenoura", 2, "Saco 5 kg", 15, None, 3.45),
    (F, "Courgette", 6, None, 6, None, 1.49),
    (F, "Abóbora", 8, None, 20, None, 0.99),
    (F, "Feijão-verde", 4, None, 4, None, 2.99),
    (F, "Alho-francês", 3, None, 8, None, 1.89),
    (F, "Tomate", 6, None, 7, None, 1.59),
    (F, "Alface", 8, None, 3, None, 0.69),
    (F, "Maçã", 15, None, 20, None, 1.29),
    (F, "Pera", 4, None, 10, None, 1.49),
    (F, "Banana", 12, None, 5, None, 1.09),
    (F, "Laranja", 10, None, 25, None, 0.99),
    (C, "Sal", 1, "Pacote 1 kg", None, None, 0.35),
    (C, "Azeite", 2, "Garrafa 1 L", 300, None, 6.49),
    (C, "Açúcar", 2, "Pacote 1 kg", None, None, 0.99),
    (C, "Leite meio-gordo", 6, "Pacote 1 L", 30, None, 0.79),
    (C, "Arroz carolino", 2, "Pacote 1 kg", 200, None, 1.15),
    (C, "Ovos", 1, "Caixa 12 un", 10, None, 2.49),
]


def linhas_stock(hoje):
    for armazem, produto, quantidade, embalagem, dias, lote, preco in STOCK:
        validade = None if dias is None else hoje + timedelta(days=dias)
        yield [armazem, produto, quantidade, embalagem, validade, lote, preco]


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


def criar_livro(dados, notas=()):
    livro = Workbook()
    instrucoes = livro.active
    instrucoes.title = "Instruções"
    instrucoes.column_dimensions["A"].width = 100
    for i, (texto, titulo) in enumerate([*INSTRUCOES, *notas], start=1):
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
        if nome == "Stock":
            for celula in folha["E"][1:]:
                celula.number_format = "dd/mm/yyyy"

    def lista(folha, coluna, valores, mensagem):
        v = DataValidation(type="list", formula1=f'"{",".join(valores)}"', allow_blank=True,
                           showErrorMessage=True, errorTitle="Valor inválido", error=mensagem)
        folha.add_data_validation(v)
        v.add(f"{coluna}2:{coluna}{LINHAS_VALIDADAS}")

    lista(livro["Produtos"], "C", ["kg", "L", "un"], "Use kg, L ou un.")
    lista(livro["Pratos"], "B", ["Sopa", "Prato", "Sobremesa", "Outro"], "Use Sopa, Prato, Sobremesa ou Outro.")
    lista(livro["Pratos"], "E", ["g", "kg", "ml", "L", "un"], "Use g, kg, ml, L ou un.")
    validade = DataValidation(type="date", operator="greaterThan", formula1="1", allow_blank=True,
                              showErrorMessage=True, errorTitle="Data inválida", error="Escreva uma data (dd/mm/aaaa).")
    livro["Stock"].add_data_validation(validade)
    validade.add(f"E2:E{LINHAS_VALIDADAS}")
    return livro


def guardar(livro, caminho):
    caminho.parent.mkdir(parents=True, exist_ok=True)
    livro.save(caminho)
    print(f"escrito {caminho.relative_to(RAIZ)}")


if __name__ == "__main__":
    hoje = date.today()
    guardar(criar_livro({}), RAIZ / "assets/modelos/modelo_importacao.xlsx")
    guardar(
        criar_livro(
            {
                "Armazéns": ARMAZENS,
                "Produtos": list(linhas_produtos()),
                "Pratos": list(linhas_pratos()),
                "Menus": list(linhas_menus()),
                "Stock": list(linhas_stock(hoje)),
            },
            notas=[
                ("", False),
                ("Lar de teste", True),
                (f"Dados de teste gerados em {hoje:%d/%m/%Y}: as validades do stock contam a partir desse dia.", False),
            ],
        ),
        RAIZ / "docs/exemplos/dados_teste_importacao.xlsx",
    )
