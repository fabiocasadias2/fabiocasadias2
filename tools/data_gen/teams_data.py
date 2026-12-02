# -*- coding: utf-8 -*-
"""Times genéricos inspirados nos reais (fonte de data/teams.json).
Linha: SIGLA|Nome|Cidade|cor1,cor2,cor3|padrão|rating|Estádio|capacidade|tipo|extras
  padrão: L liso, V listras_verticais, H listras_horizontais, D faixa_diagonal, M meio_a_meio, A aros
  estádio "-" = gerado; tipo: A arena_moderna, C estadio_classico, P estadio_pequeno
  extras: chave=valor separados por ';' (state, zone, conf, p=prestígio, country)
Nomes evocam apelidos/cores/cidades — nunca marcas registradas.
"""

COLORS = {
    "red": "#c8102e", "crimson": "#a6192e", "maroon": "#6d1a26", "claret": "#7a263a", "garnet": "#7b1e3a",
    "wine": "#5e1a2b", "pink": "#f4a6c8", "orange": "#f26b21", "yellow": "#ffd100", "gold": "#c9a227",
    "amber": "#f4a300", "lime": "#9bc53d", "green": "#00843d", "dgreen": "#0b5a2a", "emerald": "#009b77",
    "sky": "#6cace4", "celeste": "#75aadb", "blue": "#1d4fa0", "royal": "#1b45a8", "navy": "#0b1f4b",
    "purple": "#5b2a86", "violet": "#7d3c98", "black": "#111111", "white": "#ffffff", "grey": "#8a8d8f",
    "brown": "#5a3a22", "teal": "#00808b", "cream": "#efe6cf", "silver": "#c0c4c8",
}

LEAGUE_TEAMS = {
"BRA_1": """
RNC|Rubro-Negro Carioca|Rio de Janeiro|red,black,white|H|80|Estádio Maior do Rio|78000|C|state=RJ;p=5
AVP|Alviverde Paulista|São Paulo|green,white,gold|L|80|Arena Alviverde|43000|A|state=SP;p=5
ALP|Alvinegro Paulista|São Paulo|white,black,black|L|75|Arena do Povo|49000|A|state=SP;p=5
TPA|Tricolor Paulista|São Paulo|white,red,black|A|76|Estádio do Tricolor|66000|C|state=SP;p=5
PXE|Peixe Praiano|Santos|white,black,black|L|72|Vila Praiana|16000|P|state=SP;p=4
TRB|Touro de Bragança|Bragança Paulista|white,red,black|L|73|Estádio do Touro|17000|P|state=SP
MIR|Amarelão do Interior|Mirassol|yellow,green,white|L|71|Estádio do Interior|15000|P|state=SP
TRC|Tricolor Carioca|Rio de Janeiro|garnet,dgreen,white|V|76|Estádio Maior do Rio|78000|C|state=RJ;p=5
ALC|Alvinegro Carioca|Rio de Janeiro|black,white,white|V|77|Estádio do Engenho|46000|A|state=RJ;p=5
CRZ|Cruzmaltino|Rio de Janeiro|white,black,red|D|73|Estádio da Colina|22000|C|state=RJ;p=4
RAP|Raposa Celeste|Belo Horizonte|royal,white,white|L|77|Gigante da Pampulha|61000|C|state=MG;p=5
GAL|Galo Mineiro|Belo Horizonte|black,white,gold|V|76|Arena do Galo|46000|A|state=MG;p=5
TRG|Tricolor Gaúcho|Porto Alegre|sky,black,white|V|74|Arena do Sul|55000|A|state=RS;p=5
COL|Colorado Gaúcho|Porto Alegre|red,white,white|L|75|Estádio da Beira do Lago|50000|C|state=RS;p=5
ESQ|Esquadrão de Aço Baiano|Salvador|white,blue,red|L|74|Arena da Fonte|48000|A|state=BA;p=4
RNB|Rubro-Negro Baiano|Salvador|red,black,white|H|68|Estádio do Leão Baiano|30000|C|state=BA
PIC|Tricolor do Pici|Fortaleza|red,blue,white|H|71|Gigante do Ceará|63000|A|state=CE;p=4
VOZ|Vozão Alvinegro|Fortaleza|black,white,white|V|68|Gigante do Ceará|63000|A|state=CE
JUV|Papo da Serra|Caxias do Sul|green,white,white|L|66|Estádio da Serra Gaúcha|19000|P|state=RS
LIL|Leão da Ilha|Recife|red,black,gold|H|67|Ilha do Leão|26000|C|state=PE
""",
"BRA_2": """
CXA|Coxa Alviverde|Curitiba|white,dgreen,black|A|67|Estádio do Alto da Glória|40000|C|state=PR
FUR|Furacão Paranaense|Curitiba|red,black,white|V|69|Arena do Furacão|42000|A|state=PR;p=3
CHP|Verdão do Oeste|Chapecó|green,white,white|L|63|Arena do Oeste|20000|P|state=SC
LEA|Leão Azul Paraense|Belém|navy,white,white|L|62|Estádio Estadual de Belém|50000|C|state=PA
PAO|Papão da Curuzu|Belém|celeste,white,navy|V|61|Estádio Estadual de Belém|50000|C|state=PA
TIG|Tigre Carvoeiro|Criciúma|yellow,black,white|V|63|Estádio do Tigre|19000|P|state=SC
ESM|Esmeraldino Goiano|Goiânia|green,white,white|L|64|Estádio da Serrinha|15000|P|state=GO
DRA|Dragão Goiano|Goiânia|red,black,white|V|63|Estádio do Dragão|12000|P|state=GO
TIV|Tigre do Vale|Novo Horizonte|yellow,black,black|L|64|Estádio do Vale|16000|P|state=SP
GLA|Galo de Alagoas|Maceió|red,white,white|H|61|Estádio Rei de Alagoas|20000|C|state=AL
AVA|Leão da Ilha Catarinense|Florianópolis|royal,white,white|V|62|Estádio da Ressacada|17000|P|state=SC
DOU|Dourado do Pantanal|Cuiabá|yellow,dgreen,white|L|63|Arena do Pantanal|44000|A|state=MT
FAN|Fantasma de Ponta Grossa|Ponta Grossa|black,white,white|V|60|Estádio dos Campos Gerais|10000|P|state=PR
TIC|Tigrão Colorado|Goiânia|red,white,white|L|61|Estádio do Tigrão|11000|P|state=GO
COE|Coelho Mineiro|Belo Horizonte|dgreen,black,white|V|64|Arena Independência|23000|C|state=MG
PAN|Pantera de Ribeirão|Ribeirão Preto|red,white,black|L|60|Estádio da Pantera|29000|C|state=SP
FER|Locomotiva Grená|Araraquara|garnet,white,white|L|59|Arena da Fonte Luminosa|20000|P|state=SP
ONC|Onça Amazonense|Manaus|yellow,black,white|L|59|Arena da Floresta|44000|A|state=AM
VOL|Voltaço do Aço|Volta Redonda|yellow,white,black|L|58|Estádio da Cidade do Aço|20000|P|state=RJ
MAC|Macaca Campineira|Campinas|white,black,black|L|60|Estádio da Macaca|19000|C|state=SP
""",
"ENG_1": """
ART|Artilheiros do Norte de Londres|Londres|red,white,navy|L|85|Arena do Canhão|60000|A|p=5
AZM|Azuis de Manchester|Manchester|sky,white,navy|L|86|Estádio Celeste de Manchester|53000|A|p=5
VRL|Vermelhos de Liverpool|Liverpool|red,white,red|L|86|Templo Vermelho de Liverpool|61000|C|p=5
LEO|Leões de Londres Oeste|Londres|royal,white,white|L|83|Ponte Azul|40000|C|p=5
DVM|Diabos Vermelhos de Manchester|Manchester|red,white,black|L|81|Teatro Vermelho|74000|C|p=5
GAN|Galos de Londres Norte|Londres|white,navy,navy|L|80|Arena do Galo Londrino|62000|A|p=4
PEG|Pegas do Tyne|Newcastle|black,white,white|V|82|Estádio do Parque Tyne|52000|C|p=4
VIL|Leões de Birmingham|Birmingham|claret,sky,white|L|81|Estádio do Parque dos Leões|42000|C|p=4
GAI|Gaivotas da Costa Sul|Brighton|blue,white,white|V|78|Arena da Costa Sul|31000|A
MAR|Martelos do Leste|Londres|claret,sky,white|L|77|Arena Olímpica do Leste|62000|A
AGU|Águias do Palácio|Londres|red,blue,white|V|78|Estádio do Palácio Sul|25000|C
ABE|Abelhas de Londres|Londres|red,white,black|V|77|Estádio da Colmeia|17000|P
CHA|Chalé do Tâmisa|Londres|white,black,black|L|77|Estádio do Chalé|29000|C
CER|Cerejas da Costa|Bournemouth|red,black,white|V|77|Estádio da Costa|11000|P
LOB|Lobos das Midlands|Wolverhampton|amber,black,black|L|75|Estádio do Lobo|32000|C
TOF|Toffees de Liverpool|Liverpool|royal,white,white|L|76|Arena da Doca|52000|A
FLO|Floresta Vermelha|Nottingham|red,white,white|L|78|Estádio da Margem do Rio|30000|C
PAV|Brancos de Yorkshire|Leeds|white,royal,yellow|L|74|Estádio da Estrada de Leeds|37000|C
CLA|Clarets de Lancashire|Burnley|claret,sky,white|L|72|Estádio do Pântano|22000|C
GAT|Gatos Pretos do Nordeste|Sunderland|red,white,black|V|73|Estádio da Luz do Norte|49000|C
""",
"ENG_2": """
RAP|Raposas das Midlands|Leicester|royal,white,gold|L|72|Estádio da Raposa|32000|A
TRA|Tratores de Suffolk|Ipswich|royal,white,red|L|71|Estrada de Portman|30000|C
SAN|Santos do Sul|Southampton|red,white,black|V|71|Estádio de Santa Maria|32000|A
ALB|Albiões de West Bromwich|West Bromwich|navy,white,white|V|70|Estádio dos Espinheiros|26000|C
CAN|Canários de Norfolk|Norwich|yellow,green,green|L|69|Estrada de Carrow|27000|C
BOR|Boro do Teesside|Middlesbrough|red,white,white|L|70|Estádio do Rio Tees|34000|A
LAM|Lâminas de Sheffield|Sheffield|red,white,black|V|70|Estrada de Bramall|32000|C
COR|Corujas de Sheffield|Sheffield|blue,white,white|V|64|Estádio do Vale da Coruja|39000|C
CEU|Celestes de Coventry|Coventry|sky,white,navy|L|70|Arena de Coventry|32000|A
TIG|Tigres de Hull|Hull|amber,black,black|V|66|Estádio do Humber|25000|A
CAR|Carneiros de Derby|Derby|white,black,black|L|65|Estádio do Orgulho|33000|A
OLE|Oleiros de Stoke|Stoke|red,white,white|V|67|Estádio dos Oleiros|30000|A
CIS|Cisnes de Gales|Swansea|white,black,black|L|67|Estádio da Baía|21000|A
VES|Vespões de Hertfordshire|Watford|yellow,black,red|L|68|Estrada do Vicariato|22000|C
ROB|Robins de Bristol|Bristol|red,white,white|L|68|Portão de Ashton|27000|C
ROS|Rosas de Lancashire|Blackburn|royal,white,red|M|66|Parque de Ewood|31000|C
LEA|Leões do Sul de Londres|Londres|navy,white,white|L|66|Estádio da Toca|20000|C
ARQ|Arqueiros do Oeste de Londres|Londres|royal,white,white|A|65|Estrada do Loft|18000|P
LIR|Lírios de Preston|Preston|white,navy,navy|L|66|Estádio do Vale Fundo|23000|C
POM|Pompeys do Porto|Portsmouth|royal,white,red|L|65|Parque Fratton|20000|C
ADD|Addicks do Vale|Londres|red,white,white|L|64|Estádio do Vale|27000|C
AMA|Amarelos de Oxford|Oxford|yellow,navy,navy|L|63|Estádio de Oxford|12000|P
DRG|Dragões Vermelhos de Gales|Wrexham|red,white,white|L|67|Hipódromo de Wrexham|13000|P
AZB|Azuis de Birmingham|Birmingham|royal,white,white|L|68|Parque de Santo André|30000|C
""",
"ESP_1": """
MER|Merengues da Capital|Madri|white,gold,navy|L|87|Coliseu Branco da Capital|81000|A|p=5
BLA|Blaugrana Catalão|Barcelona|garnet,navy,gold|V|86|Estádio Catalão|99000|C|p=5
COL|Colchoneros da Capital|Madri|red,white,navy|V|83|Arena Metropolitana|70000|A|p=5
LEO|Leões Bascos|Bilbao|red,white,black|V|79|Catedral Basca|53000|A|p=4
SUB|Submarino Amarelo|Vila-real|yellow,navy,yellow|L|80|Estádio da Cerâmica|23000|C|p=4
VER|Verdiblancos de Sevilha|Sevilha|green,white,white|V|79|Estádio do Bosque Verde|60000|C|p=4
TXU|Txuri-Urdin de San Sebastián|San Sebastián|blue,white,white|V|78|Arena de Anoeta|39000|A|p=4
CEL|Celestes de Vigo|Vigo|sky,white,red|L|75|Estádio da Ria|29000|C
NER|Nervionenses de Sevilha|Sevilha|white,red,black|L|76|Estádio de Nervión|43000|C|p=4
MOR|Morcegos de Valência|Valência|white,black,orange|L|76|Estádio do Morcego|49000|C|p=4
GIR|Albirrojos de Girona|Girona|red,white,white|V|75|Estádio de Montilivi|14000|P
ROJ|Rojillos de Pamplona|Pamplona|red,navy,navy|L|75|Estádio de Sadar|23000|C
AZU|Azulones do Sul de Madri|Getafe|blue,white,white|L|73|Coliseu do Sul|17000|P
PER|Periquitos de Barcelona|Barcelona|blue,white,white|V|73|Arena de Cornellà|40000|A
RAY|Raio de Vallecas|Madri|white,red,red|D|74|Estádio de Vallecas|14000|P
BER|Bermellones de Maiorca|Palma|red,black,yellow|L|74|Estádio de Son Moix|26000|C
BAB|Babazorros de Vitória|Vitória-Gasteiz|blue,white,white|V|72|Estádio de Mendizorroza|19000|P
FRA|Franjiverdes de Elche|Elche|white,green,green|A|71|Estádio das Palmeiras|31000|C
GRA|Granotas de Valência|Valência|blue,garnet,white|V|71|Estádio Ciudad de Valência|26000|C
CAR|Carbayones das Astúrias|Oviedo|blue,white,white|L|70|Estádio do Carvalho|30000|C
""",
"ITA_1": """
NER|Nerazzurri de Milão|Milão|blue,black,gold|V|85|Catedral de Milão|75000|C|p=5
ROS|Rossoneri de Milão|Milão|red,black,white|V|82|Catedral de Milão|75000|C|p=5
PAR|Partenopei de Nápoles|Nápoles|sky,white,navy|L|83|Estádio do Vesúvio|54000|C|p=5
VSE|Velha Senhora de Turim|Turim|white,black,gold|V|83|Arena de Turim|41000|A|p=5
DEA|Deusa de Bérgamo|Bérgamo|black,blue,white|V|81|Arena de Bérgamo|25000|A|p=4
LOB|Lobos da Capital|Roma|garnet,amber,white|L|80|Estádio Olímpico da Capital|70000|C|p=4
AGU|Águias da Capital|Roma|sky,white,navy|L|78|Estádio Olímpico da Capital|70000|C|p=4
VIO|Viola de Florença|Florença|purple,white,red|L|78|Estádio da Viola|43000|C|p=4
ROB|Rossoblù de Bolonha|Bolonha|red,navy,white|V|79|Estádio de Bolonha|36000|C
LAR|Lariani de Como|Como|blue,white,white|L|78|Estádio do Lago|13000|P
TOU|Touro Granata|Turim|maroon,white,white|L|75|Estádio Granata|28000|C
ZEB|Zebrette de Údine|Údine|black,white,white|V|74|Arena do Friul|25000|A
GRI|Grifo de Gênova|Gênova|red,navy,white|M|73|Estádio de Marassi|36000|C
ISO|Isolani da Sardenha|Cagliari|red,navy,white|M|72|Arena da Sardenha|16000|P
GIA|Giallorossi do Salento|Lecce|yellow,red,white|V|71|Estádio do Salento|31000|C
CRO|Crociati de Parma|Parma|white,black,gold|L|72|Estádio de Tardini|22000|C
NEV|Neroverdi de Sassuolo|Sassuolo|green,black,white|V|72|Arena Neroverde|21000|A
GIB|Gialloblù de Verona|Verona|navy,yellow,yellow|L|71|Estádio de Bentegodi|39000|C
GRG|Grigiorossi de Cremona|Cremona|grey,red,white|V|70|Estádio de Zini|16000|P
PIS|Pisanos da Torre|Pisa|black,blue,white|V|70|Arena da Torre|9000|P
""",
"GER_1": """
GBV|Gigantes da Baviera|Munique|red,white,navy|L|87|Arena da Baviera|75000|A|p=5
ABV|Aurinegros do Vale do Ruhr|Dortmund|yellow,black,black|L|83|Muralha Amarela|81000|C|p=5
FAR|Farmacêuticos do Reno|Leverkusen|red,black,white|L|82|Arena do Reno|30000|A|p=4
TOU|Touros da Saxônia|Leipzig|white,red,navy|L|80|Arena da Saxônia|47000|A|p=4
AGF|Águias do Meno|Frankfurt|black,red,white|L|79|Arena do Meno|58000|A|p=4
SUA|Suábios de Estugarda|Estugarda|white,red,red|A|79|Arena da Suábia|60000|C|p=4
FLO|Floresta Negra|Friburgo|red,black,white|L|77|Arena da Floresta Negra|34000|A
LOB|Lobos da Baixa Saxônia|Wolfsburg|green,white,white|L|76|Arena do Lobo|28000|A
POT|Potros do Reno|Mönchengladbach|white,green,black|L|76|Parque dos Potros|54000|A|p=4
CAR|Carnavalescos de Mainz|Mainz|red,white,white|L|74|Arena de Mainz|33000|A
FER|Ferro de Berlim|Berlim|red,white,white|L|74|Estádio da Floresta Velha|22000|P
ALD|Aldeões de Kraichgau|Sinsheim|blue,white,white|L|76|Arena de Kraichgau|30000|A
VER|Verdes do Weser|Bremen|green,white,orange|L|75|Estádio do Weser|42000|C|p=4
FUG|Fuggerianos de Augsburgo|Augsburgo|white,red,green|L|73|Arena de Augsburgo|30000|A
BOD|Bodes de Colônia|Colônia|white,red,red|L|74|Estádio de Müngersdorf|50000|C|p=4
DIN|Dinossauros do Norte|Hamburgo|white,red,navy|L|74|Parque do Povo de Hamburgo|57000|C|p=4
HEI|Heidenheimer do Brenz|Heidenheim|red,blue,white|L|70|Arena do Brenz|15000|P
PIR|Piratas do Porto|Hamburgo|brown,white,red|L|71|Estádio do Porto Livre|29000|C
""",
"FRA_1": """
PAR|Parisienses da Capital|Paris|navy,red,white|L|85|Parque da Capital|48000|C|p=5
OCE|Olímpicos do Mediterrâneo|Marselha|white,sky,gold|L|80|Velódromo do Sul|67000|C|p=4
MON|Monegascos do Principado|Mônaco|red,white,white|D|79|Estádio do Principado|18000|P|p=4
DOG|Dogues do Norte|Lille|red,navy,white|L|79|Arena do Norte|50000|A|p=4
GON|Gones de Lyon|Lyon|white,blue,red|L|78|Arena de Lyon|59000|A|p=4
AIG|Aiglons de Nice|Nice|red,black,white|V|76|Arena da Riviera|36000|A
SAN|Sangue e Ouro de Lens|Lens|red,yellow,yellow|V|76|Estádio das Minas|38000|C
BRE|Rubro-negros da Bretanha|Rennes|red,black,white|L|76|Estádio da Bretanha|30000|C
ALS|Alsacianos de Estrasburgo|Estrasburgo|blue,white,white|L|75|Estádio do Meinau|26000|C
CAN|Canários de Nantes|Nantes|yellow,green,green|L|72|Estádio da Beaujoire|35000|C
VIO|Violetas de Toulouse|Toulouse|purple,white,white|L|73|Estádio do Garona|33000|C
PIR|Piratas de Brest|Brest|red,white,white|L|73|Estádio do Porto de Brest|15000|P
AJA|Borgonheses de Auxerre|Auxerre|white,blue,blue|L|71|Estádio da Abadia|18000|P
SCO|Scoïstes de Angers|Angers|black,white,white|V|70|Estádio do Loire|18000|P
HAV|Celestes do Havre|Le Havre|sky,navy,white|M|70|Arena do Porto|25000|A
MER|Merlus de Lorient|Lorient|orange,black,white|L|70|Estádio do Moustoir|18000|P
GRE|Grenás de Metz|Metz|maroon,white,white|L|69|Estádio do Mosela|28000|C
PFC|Azuis de Paris|Paris|navy,white,white|L|71|Estádio do Oeste de Paris|20000|C
""",
"POR_1": """
AGL|Águias da Luz|Lisboa|red,white,white|L|81|Catedral das Águias|64000|A|p=5
DRA|Dragões do Norte|Porto|blue,white,white|V|81|Estádio do Dragão Azul|50000|A|p=5
LEV|Leões Verde e Brancos|Lisboa|green,white,black|A|81|Estádio do Leão|50000|A|p=5
ARC|Arsenalistas do Minho|Braga|red,white,white|L|77|Estádio da Pedreira|30000|A|p=4
CON|Conquistadores de Guimarães|Guimarães|white,black,black|L|74|Estádio do Berço|30000|C
FAM|Famalicenses|Vila Nova de Famalicão|blue,white,white|L|72|Estádio de Famalicão|5000|P
GVI|Galos de Barcelos|Barcelos|red,blue,white|L|71|Estádio da Cidade de Barcelos|12000|P
MOR|Cónegos de Moreira|Moreira de Cónegos|green,white,white|L|70|Parque de Moreira|6000|P
EST|Canarinhos da Linha|Estoril|yellow,blue,white|L|70|Estádio da Linha|8000|P
RIO|Vilacondenses do Ave|Vila do Conde|green,white,white|V|69|Estádio do Ave|9000|P
ARO|Arouquenses|Arouca|yellow,black,black|L|69|Estádio de Arouca|5000|P
ACO|Açorianos de Santa Clara|Ponta Delgada|red,white,white|L|69|Estádio de São Miguel|13000|P
GAN|Gansos de Lisboa|Lisboa|black,white,white|L|68|Estádio do Bairro Alto|8000|P
NAC|Alvinegros da Madeira|Funchal|black,white,white|V|67|Estádio da Madeira|5000|P
ALV|Ribatejanos de Alverca|Alverca|red,blue,white|L|67|Estádio do Ribatejo|7000|P
TRI|Tricolores da Amadora|Amadora|red,green,white|V|67|Estádio da Reboleira|9000|P
TON|Auriverdes de Tondela|Tondela|yellow,green,white|V|66|Estádio de Tondela|5000|P
AVS|Avenses do Vale do Sousa|Vila das Aves|red,white,white|L|66|Estádio do Clube Desportivo|6000|P
""",
"NED_1": """
EIN|Camponeses de Eindhoven|Eindhoven|red,white,white|V|79|Estádio da Luz Elétrica|35000|A|p=4
ROT|Banheira de Roterdã|Roterdã|red,white,black|M|79|Banheira de Roterdã|47000|C|p=4
AMS|Filhos dos Deuses de Amsterdã|Amsterdã|white,red,red|V|78|Arena de Amsterdã|55000|A|p=4
ALK|Queijeiros de Alkmaar|Alkmaar|red,white,white|L|76|Estádio do Queijo|19000|A
TUK|Tukkers de Enschede|Enschede|red,white,white|L|74|Arena de Twente|30000|A
DOM|Domstedelingen de Utrecht|Utrecht|red,white,white|L|73|Estádio Galgenwaard|23000|C
NIJ|Nijmegenses|Nijmegen|red,green,black|V|72|Estádio de Goffert|12500|P
WAG|Águias de Deventer|Deventer|red,yellow,yellow|V|71|Estádio Adelaarshorst|10000|P
FRI|Frísios de Heerenveen|Heerenveen|blue,white,red|V|70|Arena da Frísia|27000|A
KAS|Senhores do Castelo|Roterdã|red,white,white|V|69|Estádio do Castelo|11000|P
SIT|Fortunezen de Sittard|Sittard|yellow,green,green|L|68|Estádio de Sittard|12500|P
TRE|Orgulho do Norte|Groningen|green,white,white|L|69|Arena de Groningen|22000|A
ALM|Heraclieden de Almelo|Almelo|black,white,white|V|68|Estádio de Erve Asito|12000|P
ZWO|Azuis de Zwolle|Zwolle|blue,white,white|V|68|Estádio de Zwolle|14000|P
KRA|Kralingers de Roterdã|Roterdã|red,black,white|L|67|Estádio Woudestein|4500|P
BRD|Bredaneses|Breda|yellow,black,black|L|67|Estádio de Breda|19000|C
PEI|Pescadores de Volendam|Volendam|orange,black,white|L|66|Estádio do Dique|7000|P
WIT|Leões Brancos de Velsen|Velsen|white,red,red|L|65|Estádio de Buitenhof|3000|P
""",
"ARG_1": """
XEN|Xeneizes da Ribera|Buenos Aires|navy,yellow,yellow|A|80|Caixa de Bombons|54000|C|zone=A;p=5
MIL|Millonarios de Núñez|Buenos Aires|white,red,black|D|80|Monumental de Núñez|84000|C|zone=B;p=5
ACA|Academia de Avellaneda|Avellaneda|celeste,white,navy|V|77|Cilindro de Avellaneda|51000|C|zone=B;p=4
ROJ|Rojo de Avellaneda|Avellaneda|red,white,black|L|74|Estádio do Rojo|49000|C|zone=A;p=4
CIC|Ciclón de Boedo|Buenos Aires|blue,red,white|V|73|Novo Gasômetro|47000|C|zone=A;p=4
FOR|Fortín de Liniers|Buenos Aires|white,blue,blue|L|75|Estádio do Fortín|49000|C|zone=B;p=4
PIN|Pincharratas de La Plata|La Plata|red,white,black|V|75|Estádio Uno|30000|A|zone=A;p=4
LOB|Lobo Platense|La Plata|white,navy,navy|A|71|Bosque Platense|28000|C|zone=B
CAN|Canallas de Rosario|Rosário|navy,yellow,yellow|V|73|Gigante de Arroyito|41000|C|zone=B;p=4
LEP|Leprosos de Rosario|Rosário|red,black,white|M|71|Coloso do Parque|42000|C|zone=A
TAL|Albiazules de Córdoba|Córdoba|blue,white,white|V|74|Estádio Olímpico de Córdoba|57000|C|zone=B
PIR|Piratas de Córdoba|Córdoba|celeste,white,navy|L|72|Gigante de Alberdi|30000|C|zone=A
GLO|Globo de Parque Patricios|Buenos Aires|white,red,red|L|71|Palácio do Globo|48000|C|zone=B
GRA|Granate do Sul|Lanús|maroon,white,white|L|73|Fortaleza Granate|47000|C|zone=A
BIC|Bichos Colorados de La Paternal|Buenos Aires|red,white,white|L|72|Estádio de La Paternal|26000|P|zone=B
TAD|Taladro do Sul|Banfield|green,white,white|V|69|Estádio do Taladro|34000|C|zone=A
HAL|Halcón de Varela|Florencio Varela|yellow,green,green|L|71|Estádio do Falcão|20000|P|zone=B
CAL|Calamar de Vicente López|Vicente López|white,brown,brown|L|70|Estádio Ciudad de Vicente López|28000|C|zone=A
MAT|Matador de Victoria|Victoria|blue,red,white|A|69|Estádio de Victoria|26000|C|zone=B
TOM|Tomba Mendocino|Mendoza|blue,white,white|V|69|Estádio de Godoy Cruz|15000|P|zone=A
TAT|Tatengue de Santa Fe|Santa Fe|red,white,white|V|69|Estádio 15 de Abril|28000|C|zone=B
GLC|Gloria de Córdoba|Córdoba|red,white,white|V|68|Estádio Monumental de Alta Córdoba|26000|C|zone=A
GUA|Guapo de Barracas|Buenos Aires|red,white,white|L|67|Estádio de Barracas|5000|P|zone=B
AZG|Azul de Mendoza|Mendoza|blue,white,white|L|68|Estádio do Parque Mendocino|24000|C|zone=A
VER|Verde de Junín|Junín|green,white,white|L|66|Estádio de Junín|22000|C|zone=B
FEC|Ferroviário de Santiago|Santiago del Estero|black,white,white|V|67|Estádio Único de Santiago|30000|A|zone=A
DEC|Decano de Tucumán|San Miguel de Tucumán|celeste,white,white|V|68|Monumental de Tucumán|35000|C|zone=B
TIB|Tiburón de Mar del Plata|Mar del Plata|green,yellow,yellow|L|66|Estádio do Mar|35000|C|zone=A
""",
"MEX_1": """
AGM|Águias da Cidade do México|Cidade do México|yellow,navy,navy|L|77|Colosso de Santa Úrsula|83000|C|p=5
CHV|Chivas Rayadas de Guadalajara|Guadalajara|red,white,navy|V|75|Estádio de Zapopan|46000|A|p=5
CEM|Cementeros Celestes|Cidade do México|blue,white,red|L|76|Estádio da Cidade dos Esportes|33000|C|p=4
UNI|Universitários do Pedregal|Cidade do México|gold,navy,navy|L|73|Olímpico Universitário|48000|C|p=4
FEL|Felinos do Norte|Monterrey|yellow,blue,blue|L|77|Vulcão Universitário|42000|C|p=4
RAY|Rayados de Monterrey|Monterrey|navy,white,white|V|77|Gigante de Aço|53000|A|p=4
DIA|Diablos Rojos de Toluca|Toluca|red,white,white|L|76|Infernito Vermelho|30000|C|p=4
TUZ|Tuzos de Pachuca|Pachuca|navy,white,white|V|73|Estádio Hidalgo|27000|C
FIE|Esmeraldas de León|León|green,white,white|L|72|Estádio do Bajío|31000|C
GUE|Guerreiros da Laguna|Torreón|green,white,white|V|70|Território dos Guerreiros|30000|A
ZOR|Rojinegros de Guadalajara|Guadalajara|red,black,white|M|70|Estádio Jalisco|55000|C
RAI|Rayos de Aguascalientes|Aguascalientes|red,white,white|V|69|Estádio Victoria|23000|C
FRJ|Franja de Puebla|Puebla|white,blue,blue|D|68|Estádio de Puebla|51000|C
GAB|Gallos Blancos de Querétaro|Querétaro|white,blue,black|L|68|Estádio Corregidora|35000|C
MAZ|Cañoneros de Mazatlán|Mazatlán|purple,white,white|L|66|Estádio de Mazatlán|25000|A
BRA|Bravos de Juárez|Ciudad Juárez|red,green,white|L|67|Estádio Olímpico da Fronteira|20000|C
SLP|Rojiblancos de San Luis|San Luis Potosí|red,white,navy|V|67|Estádio de San Luis|25000|C
XOL|Xolos de Tijuana|Tijuana|red,black,black|V|68|Arena da Fronteira|27000|A
""",
"USA_1": """
MIA|Garças Rosadas de Miami|Miami|pink,black,white|L|75|Arena das Garças|21000|A|conf=Leste;p=4
CLB|Tripulação de Columbus|Columbus|yellow,black,black|L|72|Arena da Tripulação|20000|A|conf=Leste
CIN|Leões Laranja de Cincinnati|Cincinnati|orange,navy,white|L|72|Parque do Rio Ohio|26000|A|conf=Leste
ORL|Leões Roxos de Orlando|Orlando|purple,gold,white|L|71|Arena da Cidade|25000|A|conf=Leste
NYC|Celestes de Nova York|Nova York|sky,navy,orange|L|71|Estádio do Bronx|28000|A|conf=Leste
NYT|Touros de Nova Jersey|Harrison|red,white,yellow|L|70|Arena dos Touros|25000|A|conf=Leste
FIL|União da Filadélfia|Filadélfia|navy,gold,white|L|72|Estádio do Rio Delaware|18500|A|conf=Leste
CHA|Coroa de Charlotte|Charlotte|blue,black,white|L|70|Estádio da Coroa|38000|A|conf=Leste
ATL|Cinco Listras de Atlanta|Atlanta|red,black,gold|V|70|Arena do Pêssego|42000|A|conf=Leste
NAS|Música de Nashville|Nashville|gold,navy,navy|L|70|Parque da Música|30000|A|conf=Leste
NEI|Revolução da Nova Inglaterra|Foxborough|navy,red,white|L|68|Estádio da Revolução|65000|A|conf=Leste
CHF|Fogo de Chicago|Chicago|red,white,navy|L|68|Campo do Lago|61000|C|conf=Leste
TOR|Vermelhos de Toronto|Toronto|red,grey,white|L|68|Campo do Lago Ontário|30000|A|conf=Leste;country=CAN
DCU|Águias Negras da Capital|Washington|black,red,white|L|67|Arena do Potomac|20000|A|conf=Leste
LAF|Negro e Ouro de Los Angeles|Los Angeles|black,gold,gold|L|74|Arena do Centro de LA|22000|A|conf=Oeste;p=4
GAL|Galáxia de Los Angeles|Carson|white,navy,gold|L|72|Parque Esportivo da Galáxia|27000|A|conf=Oeste;p=4
SEA|Sondadores de Seattle|Seattle|green,blue,white|L|72|Campo do Pacífico|37000|A|conf=Oeste
POR|Lenhadores de Portland|Portland|green,gold,white|L|70|Parque das Rosas|25000|A|conf=Oeste
VAN|Baleias Brancas de Vancouver|Vancouver|white,navy,sky|L|70|Arena da Colúmbia Britânica|54000|A|conf=Oeste;country=CAN
SDG|Ondas de San Diego|San Diego|navy,sky,white|L|69|Estádio da Baía|35000|A|conf=Oeste
MIN|Mergulhões de Minnesota|Saint Paul|grey,sky,black|L|69|Parque dos Lagos|19500|A|conf=Oeste
RAP|Corredeiras do Colorado|Denver|claret,sky,white|L|67|Parque das Montanhas|18000|A|conf=Oeste
RSL|Reais do Lago Salgado|Sandy|claret,blue,gold|L|68|Estádio do Deserto|20000|A|conf=Oeste
HOU|Dínamos de Houston|Houston|orange,black,white|L|68|Arena do Petróleo|22000|A|conf=Oeste
DAL|Toros de Dallas|Frisco|red,blue,white|A|68|Estádio da Pradaria|20500|A|conf=Oeste
SKC|Esportistas do Kansas|Kansas City|sky,navy,white|L|67|Parque do Kansas|18500|A|conf=Oeste
AUS|Verdes de Austin|Austin|green,black,white|L|68|Arena do Texas Central|20700|A|conf=Oeste
SLU|Cidade de São Luís|St. Louis|red,navy,yellow|L|66|Parque da Cidade|22500|A|conf=Oeste
""",
"JPN_1": """
CHI|Cervos de Kashima|Kashima|crimson,navy,white|L|71|Estádio dos Cervos|40000|A|p=4
KAS|Reis Amarelos de Kashiwa|Kashiwa|yellow,black,black|L|69|Estádio de Kashiwa|15000|P
QUI|Púrpuras de Quioto|Quioto|purple,white,gold|L|68|Estádio de Kameoka|21000|A
HIR|Arqueiros de Hiroshima|Hiroshima|violet,white,white|L|70|Estádio das Três Flechas|28000|A
KOB|Carmesins de Kobe|Kobe|crimson,black,white|L|71|Estádio do Porto de Kobe|30000|A|p=4
MAC|Azuis de Machida|Machida|navy,white,white|L|70|Estádio das Colinas|15000|P
URA|Diamantes Vermelhos de Saitama|Saitama|red,black,white|L|71|Arena de Saitama|63000|A|p=4
KAW|Golfinhos de Kawasaki|Kawasaki|sky,black,white|V|70|Estádio de Todoroki|26000|C
OSA|Azul-negros de Osaka|Suita|blue,black,white|V|69|Arena de Suita|39000|A
CER|Cerejeiras de Osaka|Osaka|pink,navy,white|L|68|Estádio do Parque Nagai|25000|C
TOK|Gás de Tóquio|Tóquio|blue,red,white|V|68|Estádio de Chofu|49000|A
MAR|Marinheiros de Yokohama|Yokohama|blue,white,red|L|70|Estádio Internacional de Yokohama|72000|A|p=4
NAG|Orcas de Nagoya|Nagoya|red,orange,white|L|68|Estádio do Vale de Nagoya|44000|A
PUL|Pulsantes de Shizuoka|Shizuoka|orange,navy,white|L|66|Estádio Nihondaira|20000|P
VES|Vespas de Fukuoka|Fukuoka|navy,silver,white|L|66|Estádio do Porto de Hakata|22000|C
VER|Verdes de Tóquio|Tóquio|green,white,white|L|66|Estádio de Chofu Oeste|49000|A
SHO|Ondas de Shonan|Hiratsuka|lime,blue,white|L|65|Estádio da Praia de Shonan|15000|P
FAG|Faisões de Okayama|Okayama|crimson,navy,white|L|64|Estádio do Castelo Negro|20000|C
""",
"KOR_1": """
ULS|Tigres de Ulsan|Ulsan|blue,yellow,white|L|70|Estádio de Munsu|44000|A|p=4
POH|Aço de Pohang|Pohang|red,black,white|V|69|Estádio do Aço|17000|P
JEO|Motores Verdes de Jeonbuk|Jeonju|green,black,white|L|71|Castelo de Jeonju|42000|A|p=4
SEU|Capitais de Seul|Seul|red,black,white|V|69|Estádio Mundialista de Seul|66000|A
GAN|Ursos de Gangwon|Chuncheon|orange,navy,white|L|66|Estádio de Gangneung|22000|P
GIM|Soldados de Gimcheon|Gimcheon|red,white,navy|L|67|Estádio de Gimcheon|25000|P
SUW|Cidadãos de Suwon|Suwon|navy,red,white|L|65|Estádio de Suwon|11000|P
JEJ|Laranjas de Jeju|Seogwipo|orange,black,white|L|66|Estádio da Ilha|35000|A
DAE|Cidadãos de Daejeon|Daejeon|purple,green,white|L|67|Estádio Mundialista de Daejeon|40000|A
DAG|Azuis de Daegu|Daegu|sky,navy,white|L|65|Arena de Daegu|12000|A
GWA|Amarelos de Gwangju|Gwangju|yellow,red,white|L|65|Estádio de Gwangju|10000|P
ANY|Violetas de Anyang|Anyang|purple,white,white|L|64|Estádio de Anyang|17000|P
""",
"KSA_1": """
ZAI|Zaeem Azul de Riade|Riade|blue,white,white|L|81|Arena do Reino|68000|A|p=5
GLO|Globais Amarelos de Riade|Riade|yellow,navy,white|L|80|Arena Universitária de Riade|25000|A|p=5
TIG|Tigres de Jedá|Jedá|yellow,black,black|V|80|Estádio da Joia do Mar|62000|A|p=5
REA|Reais Verdes de Jedá|Jedá|green,white,white|L|79|Estádio da Joia do Mar|62000|A|p=4
QAD|Qadsienses de Khobar|Khobar|red,yellow,yellow|L|77|Estádio de Khobar|15000|P
COM|Comandantes de Dammam|Dammam|green,red,white|L|74|Estádio do Golfo|35000|A
LBR|Leões Brancos de Riade|Riade|white,black,black|L|74|Estádio dos Leões|22000|C
TAA|Cooperadores de Buraidah|Buraidah|yellow,navy,navy|L|73|Estádio de Buraidah|25000|A
FAT|Conquistadores de Al-Ahsa|Al-Ahsa|blue,white,white|L|70|Estádio do Oásis|20000|C
GOL|Golfinhos do Golfo|Saihat|green,yellow,yellow|L|70|Estádio de Saihat|10000|P
FAY|Laranjas de Majmaah|Majmaah|orange,blue,white|L|69|Estádio de Majmaah|7000|P
RIY|Vermelhos de Riade|Riade|red,black,white|L|68|Estádio do Centro de Riade|22000|C
KHO|Imortais de Ar-Rass|Ar-Rass|red,white,white|L|67|Estádio de Ar-Rass|8000|P
HAZ|Firmes de Ar-Rass|Ar-Rass|purple,yellow,white|L|66|Estádio do Planalto|8000|P
OKH|Fortes de Najran|Najran|green,yellow,yellow|L|66|Estádio de Najran|10000|P
NEO|Futuristas do Mar Vermelho|Tabuk|black,gold,gold|L|70|Arena do Futuro|20000|A
DAM|Montanheses de Khamis|Khamis Mushait|red,yellow,yellow|L|68|Estádio das Montanhas de Asir|25000|C
NAJ|Estrela de Unaizah|Unaizah|green,white,white|L|65|Estádio de Unaizah|8000|P
""",
"MAR_1": """
WID|Vermelhos de Casablanca|Casablanca|red,white,white|L|72|Complexo Esportivo de Casablanca|45000|C|p=4
VER|Águias Verdes de Casablanca|Casablanca|green,white,white|L|72|Complexo Esportivo de Casablanca|45000|C|p=4
MIL|Militares de Rabat|Rabat|red,green,white|L|71|Estádio da Capital Marroquina|52000|A
BER|Laranjas de Berkane|Berkane|orange,black,black|L|72|Estádio Municipal de Berkane|15000|P
FUS|Conquistadores de Rabat|Rabat|red,white,green|L|68|Estádio de Rabat|12000|P
FES|Maghrebinos de Fez|Fez|yellow,black,black|L|67|Complexo Esportivo de Fez|45000|A
HAS|Hassanienses de Agadir|Agadir|red,yellow,white|L|67|Estádio de Agadir|45000|A
TAN|Unidos de Tânger|Tânger|blue,white,white|L|68|Grande Estádio de Tânger|65000|A
DIF|Defensores de El Jadida|El Jadida|green,white,white|V|66|Estádio de El Jadida|15000|P
SAF|Olímpicos de Safi|Safi|blue,red,white|L|66|Estádio El Massira|15000|P
TOU|Unionistas de Touarga|Rabat|yellow,blue,blue|L|65|Estádio de Touarga|5000|P
MEK|Codistas de Meknès|Meknès|red,green,white|L|64|Estádio de Honra de Meknès|20000|C
KAW|Estrelas de Marrakech|Marrakech|red,white,white|L|65|Grande Estádio de Marrakech|45000|A
ZEM|Renascentes de Zemamra|Zemamra|blue,white,white|L|63|Estádio de Zemamra|5000|P
OUJ|Orientais de Oujda|Oujda|green,white,white|V|64|Estádio de Honra de Oujda|35000|C
YAC|Planície de Berrechid|Berrechid|red,black,white|L|63|Estádio de Berrechid|6000|P
""",
"NGA_1": """
ELE|Elefantes de Aba|Aba|blue,white,white|L|63|Estádio de Aba|16000|P|p=3
PIL|Pilares de Kano|Kano|yellow,blue,white|L|61|Estádio de Kano|16000|P
RAN|Antílopes Voadores de Enugu|Enugu|red,white,white|L|62|Estádio de Enugu|22000|C
SHO|Estrelas Atiradoras de Ibadan|Ibadan|sky,white,white|L|60|Estádio de Ibadan|18000|C
REM|Estrelas de Ikenne|Ikenne|yellow,blue,white|L|61|Estádio de Ikenne|10000|P
RIV|Unidos dos Rios|Port Harcourt|blue,white,white|L|63|Estádio do Delta|38000|A
PLA|Unidos do Planalto|Jos|yellow,green,white|L|61|Novo Estádio de Jos|15000|P
LOB|Estrelas de Makurdi|Makurdi|sky,navy,white|L|60|Estádio de Makurdi|15000|P
KWA|Unidos de Kwara|Ilorin|orange,green,white|L|59|Estádio de Kwara|18000|C
BEN|Seguradores de Benin|Benin City|blue,white,white|L|60|Estádio de Benin City|20000|C
SUN|Estrelas do Sol de Akure|Akure|yellow,black,white|L|58|Estádio de Akure|10000|P
AKW|Unidos de Akwa|Uyo|green,white,white|L|59|Ninho de Águias de Uyo|30000|A
HEA|Coração de Owerri|Owerri|red,white,white|L|59|Estádio de Owerri|10000|P
TOR|Tornados do Níger|Minna|yellow,black,black|L|58|Estádio de Minna|10000|P
ABI|Guerreiros de Abia|Umuahia|yellow,green,green|L|58|Estádio de Umuahia|7000|P
KAT|Unidos de Katsina|Katsina|red,blue,white|L|57|Estádio de Katsina|15000|P
NAS|Solidários de Nasarawa|Lafia|yellow,blue,white|L|57|Estádio de Lafia|8000|P
IKO|Cidade de Ikorodu|Ikorodu|blue,white,white|L|58|Estádio Onikan|10000|P
""",
"URU_1": """
BOL|Bolsilludos de Montevidéu|Montevidéu|white,navy,red|L|72|Parque Central|34000|C|p=4
MAN|Manyas Aurinegros|Montevidéu|yellow,black,black|V|72|Campeão do Século|40000|A|p=4
NEG|Negriazules de Belvedere|Montevidéu|black,blue,white|V|67|Estádio de Belvedere|10000|P
VIO|Violetas do Parque|Montevidéu|violet,white,white|L|66|Estádio do Parque Rodó|16000|P
FRA|Franjeados da Curva|Montevidéu|white,black,black|D|65|Estádio Jardines|18000|P
ACA|Académicos de Sayago|Montevidéu|green,white,white|V|63|Parque Roberto|8000|P
BOH|Bohemios do Prado|Montevidéu|black,white,white|V|64|Parque do Prado|11000|P
BOS|Rio de Boston|Montevidéu|red,white,white|L|63|Estádio do Rio|5000|P
ARA|Arachanes de Melo|Melo|blue,white,white|L|62|Estádio de Melo|9000|P
PLZ|Colonienses da Praça|Colonia|green,white,white|V|61|Estádio de Colonia|6000|P
GAU|Gaúchos de La Teja|Montevidéu|red,yellow,yellow|V|61|Parque de La Teja|8000|P
DAR|Darseneros de Montevidéu|Montevidéu|red,white,white|D|62|Parque do Porto|6000|P
CER|Villeros del Cerro|Montevidéu|celeste,white,white|L|61|Estádio do Cerro|25000|C
JUP|Juventude de Las Piedras|Las Piedras|yellow,white,black|L|61|Estádio de Las Piedras|6000|P
MRM|Cebritas de Miramar|Montevidéu|black,white,white|V|60|Estádio de Miramar|4000|P
MAL|Maldonadenses|Maldonado|red,green,white|L|60|Estádio Campus de Maldonado|22000|C
""",
"COL_1": """
VDL|Verdolagas de Medellín|Medellín|green,white,white|V|72|Estádio Metropolitano de Medellín|45000|C|p=4
EMB|Embaixadores de Bogotá|Bogotá|blue,white,white|L|71|Estádio El Campín|36000|C|p=4
MEC|Mecha Escarlate de Cali|Cali|red,white,white|L|70|Estádio Olímpico de Cali|38000|C|p=4
AZC|Azucareros de Cali|Palmira|green,white,white|L|68|Estádio de Palmaseca|52000|A
TIB|Tubarões de Barranquilla|Barranquilla|red,white,blue|V|70|Estádio Metropolitano do Caribe|46000|A|p=4
CAR|Cardeais de Bogotá|Bogotá|red,white,white|L|69|Estádio El Campín|36000|C
POD|Poderoso de Medellín|Medellín|red,blue,white|L|68|Estádio Metropolitano de Medellín|45000|C
BLC|Brancos de Manizales|Manizales|white,black,red|L|67|Estádio Palogrande|36000|C
PIJ|Pijaos do Tolima|Ibagué|wine,gold,white|L|68|Estádio de Ibagué|28000|C
LEP|Leopardos de Bucaramanga|Bucaramanga|yellow,green,white|L|67|Estádio de Bucaramanga|25000|C
MTC|Matecaña de Pereira|Pereira|yellow,red,white|V|66|Estádio do Café|30000|C
NAR|Laranjas de Envigado|Envigado|orange,green,white|L|63|Estádio Polideportivo Sur|12000|P
VOL|Vulcânicos de Pasto|Pasto|red,blue,yellow|L|64|Estádio Libertad|20000|P
AGD|Águias Douradas de Rionegro|Rionegro|gold,black,white|L|65|Estádio de Rionegro|14000|P
ALI|Aliança de Valledupar|Valledupar|yellow,green,white|L|62|Estádio de Valledupar|11000|P
FOR|Fortaleza de Bogotá|Bogotá|green,white,white|L|63|Estádio Metropolitano de Techo|10000|P
LLA|Llaneros de Villavicencio|Villavicencio|red,white,white|L|62|Estádio Bello Horizonte|15000|P
CHC|Chicó de Tunja|Tunja|blue,white,white|L|61|Estádio La Independencia|20000|P
CIC|Ciclone Bananeiro|Santa Marta|red,blue,white|V|62|Estádio Sierra Nevada|16000|P
INB|Seguradores de Bogotá|Bogotá|red,black,white|L|63|Estádio Metropolitano de Techo|10000|P
""",
"CHI_1": """
CAC|Cacique de Macul|Santiago|white,black,black|L|71|Monumental de Macul|47000|C|p=4
LEU|Leões Azuis do Chile|Santiago|blue,red,white|L|70|Estádio Nacional|48000|C|p=4
CRU|Cruzados de San Carlos|Santiago|white,blue,blue|A|70|Estádio de San Carlos|20000|A|p=4
PIR|Piratas de Coquimbo|Coquimbo|yellow,black,black|L|67|Estádio do Porto de Coquimbo|18000|P
ARB|Árabes de Santiago|Santiago|white,green,red|L|66|Estádio de La Cisterna|12000|P
CEL|Celestes de Rancagua|Rancagua|celeste,white,white|L|66|Estádio El Teniente|14000|P
ACE|Aceros do Sul|Talcahuano|blue,black,white|V|66|Estádio Huachipato|10000|A
ITA|Itálicos de La Florida|Santiago|green,white,red|L|65|Estádio Bicentenário de La Florida|12000|P
MIN|Mineiros do Deserto|El Salvador|orange,white,white|L|64|Estádio El Cobre|12000|P
RUL|Ruleteros de Viña|Viña del Mar|blue,gold,white|L|65|Estádio Sausalito|22000|C
CAL|Cementeros de La Calera|La Calera|red,white,white|L|64|Estádio de La Calera|10000|P
CHL|Diablos de Chillán|Chillán|red,white,white|L|64|Estádio Bicentenário de Chillán|12000|P
DRA|Dragões Celestes de Iquique|Iquique|sky,white,white|L|63|Estádio Tierra de Campeones|13000|P
PAP|Papayeros de La Serena|La Serena|red,white,white|L|63|Estádio La Portada|18000|P
LIM|Limacheños|Limache|blue,white,white|L|62|Estádio de Limache|5000|P
HIS|Hispanos de Santiago|Santiago|red,yellow,yellow|L|65|Estádio Santa Laura|19000|C
""",
"BEL_1": """
BLZ|Azul-Negros de Bruges|Bruges|blue,black,white|V|77|Estádio de Bruges|29000|C|p=4
USG|Unionistas de Saint-Gilles|Bruxelas|yellow,blue,blue|L|75|Parque Duden|9000|P
MLV|Malvas de Bruxelas|Bruxelas|purple,white,white|L|74|Parque Astrid|22000|C|p=4
GEN|Mineiros de Genk|Genk|blue,white,white|L|74|Arena de Genk|24000|A
BUF|Búfalos de Gante|Gante|blue,white,white|L|72|Arena de Gante|20000|A
GVA|Grande Velho de Antuérpia|Antuérpia|red,white,white|L|72|Estádio Bosuil|16000|C
ROU|Rouches de Liège|Liège|red,white,white|L|71|Estádio de Sclessin|27000|C
MEC|Malinois de Mechelen|Mechelen|yellow,red,red|V|70|Estádio de Mechelen|16000|P
KEM|Kemphanen de Westerlo|Westerlo|yellow,blue,blue|L|69|Estádio Het Kuipje|8000|P
ZEB|Zebras de Charleroi|Charleroi|black,white,white|V|69|Estádio do País de Charleroi|15000|C
LEU|Leuvenses|Lovaina|red,white,green|L|68|Estádio Den Dreef|10000|P
CER|Cercle Verde-Negro|Bruges|green,black,white|V|67|Estádio de Bruges|29000|C
STV|Canários de Sint-Truiden|Sint-Truiden|yellow,blue,blue|L|67|Estádio de Sint-Truiden|14000|P
DEN|Verruers de Dender|Denderleeuw|blue,white,white|L|65|Estádio de Dender|6000|P
ZUL|Essevee de Waregem|Waregem|red,green,white|L|66|Arena de Waregem|12000|P
LOU|Lobos de La Louvière|La Louvière|green,white,white|L|64|Estádio do Tivoli|8000|P
""",
}

# Clubes só de estaduais/regionais (sem liga nacional modelada; disputam estadual/regional e Copa do Brasil).
STATE_ONLY = """
BUG|Bugre Campineiro|Campinas|green,white,white|L|58|Estádio Brinco de Ouro|29000|C|state=SP
LUS|Lusa Paulistana|São Paulo|red,green,white|H|57|Estádio do Canindé|21000|C|state=SP
BAN|Alvirrubro de Bangu|Rio de Janeiro|red,white,white|V|55|Estádio de Moça Bonita|9000|P|state=RJ
MAD|Tricolor Suburbano|Rio de Janeiro|yellow,blue,red|L|54|Estádio do Subúrbio|5000|P|state=RJ
NIG|Laranja da Baixada|Nova Iguaçu|orange,white,white|L|55|Estádio Laranjão|8000|P|state=RJ
LUI|Lusa Insular|Rio de Janeiro|red,green,white|L|53|Estádio Luso-Brasileiro|6000|P|state=RJ
BOV|Boavista de Saquarema|Saquarema|green,white,white|L|52|Estádio de Saquarema|4000|P|state=RJ
TOM|Gavião de Tombos|Tombos|yellow,red,white|L|56|Estádio de Tombos|4000|P|state=MG
VIN|Leão do Bonfim|Nova Lima|red,white,white|L|52|Estádio do Bonfim|15000|P|state=MG
UBE|Verdão do Triângulo|Uberlândia|green,white,white|L|53|Parque do Sabiá|50000|C|state=MG
ATH|Esquadrão de São João|São João del-Rei|black,white,white|V|57|Arena das Vertentes|5000|P|state=MG
POU|Dragão do Sul de Minas|Pouso Alegre|red,blue,white|L|51|Estádio Manduzão|8000|P|state=MG
CXS|Grená da Serra|Caxias do Sul|garnet,white,white|L|57|Estádio Centenário|22000|C|state=RS
XAV|Xavante de Pelotas|Pelotas|red,black,white|L|54|Estádio da Baixada Pelotense|18000|C|state=RS
YPI|Canarinho do Norte Gaúcho|Erechim|yellow,green,white|L|55|Estádio Colosso da Lagoa|20000|C|state=RS
ZEQ|Zequinha da Zona Norte|Porto Alegre|blue,white,white|L|53|Estádio Passo d'Areia|10000|P|state=RS
NOI|Anilado do Vale|Novo Hamburgo|blue,white,white|L|53|Estádio do Vale|6000|P|state=RS
NAU|Timbu Alvirrubro|Recife|red,white,white|V|56|Estádio dos Aflitos|22000|C|state=PE
SCR|Cobra Coral|Recife|red,black,white|H|54|Estádio do Arruda|60000|C|state=PE
"""

# Clássicos (pares de ids). Ficam simétricos em rival_ids.
RIVALS = """
BRA_RNC BRA_TRC; BRA_RNC BRA_ALC; BRA_RNC BRA_CRZ; BRA_TRC BRA_ALC; BRA_TRC BRA_CRZ; BRA_ALC BRA_CRZ;
BRA_AVP BRA_ALP; BRA_AVP BRA_TPA; BRA_AVP BRA_PXE; BRA_ALP BRA_TPA; BRA_ALP BRA_PXE; BRA_TPA BRA_PXE;
BRA_RAP BRA_GAL; BRA_TRG BRA_COL; BRA_ESQ BRA_RNB; BRA_PIC BRA_VOZ; BRA_LIL BRA_NAU; BRA_LIL BRA_SCR; BRA_NAU BRA_SCR;
BRA_CXA BRA_FUR; BRA_LEA BRA_PAO; BRA_ESM BRA_DRA; BRA_ESM BRA_TIC; BRA_MAC BRA_BUG; BRA_JUV BRA_CXS; BRA_AVA BRA_TIG;
ENG_ART ENG_GAN; ENG_ART ENG_LEO; ENG_AZM ENG_DVM; ENG_VRL ENG_TOF; ENG_VRL ENG_DVM; ENG_LEO ENG_GAN; ENG_MAR ENG_LEA;
ENG_PEG ENG_GAT; ENG_VIL ENG_AZB; ENG_GAI ENG_AGU; ENG_LAM ENG_COR; ENG_FLO ENG_CAR; ENG_LOB ENG_ALB; ENG_CER ENG_SAN;
ESP_MER ESP_BLA; ESP_MER ESP_COL; ESP_VER ESP_NER; ESP_BLA ESP_PER; ESP_LEO ESP_TXU; ESP_MOR ESP_GRA; ESP_COL ESP_AZU;
ITA_NER ITA_ROS; ITA_NER ITA_VSE; ITA_LOB ITA_AGU; ITA_VSE ITA_TOU; ITA_PAR ITA_LOB; ITA_VIO ITA_VSE; ITA_ROB ITA_VIO;
GER_GBV GER_ABV; GER_ABV GER_FAR; GER_BOD GER_POT; GER_DIN GER_VER; GER_DIN GER_PIR; GER_AGF GER_CAR;
FRA_PAR FRA_OCE; FRA_GON FRA_OCE; FRA_DOG FRA_SAN; FRA_AIG FRA_MON; FRA_BRE FRA_CAN;
POR_AGL POR_DRA; POR_AGL POR_LEV; POR_DRA POR_LEV; POR_ARC POR_CON;
NED_AMS NED_ROT; NED_AMS NED_EIN; NED_EIN NED_ROT; NED_ROT NED_KAS;
ARG_XEN ARG_MIL; ARG_ACA ARG_ROJ; ARG_CIC ARG_GLO; ARG_PIN ARG_LOB; ARG_CAN ARG_LEP; ARG_TAL ARG_PIR; ARG_XEN ARG_CIC;
MEX_AGM MEX_CHV; MEX_AGM MEX_UNI; MEX_AGM MEX_CEM; MEX_FEL MEX_RAY; MEX_CHV MEX_ZOR;
USA_LAF USA_GAL; USA_NYC USA_NYT; USA_SEA USA_POR; USA_POR USA_VAN; USA_MIA USA_ORL;
JPN_URA JPN_CHI; JPN_OSA JPN_CER; JPN_KAW JPN_TOK; JPN_TOK JPN_VER;
KOR_ULS KOR_POH; KOR_JEO KOR_SEU; KOR_SEU KOR_SUW;
KSA_ZAI KSA_GLO; KSA_TIG KSA_REA; KSA_ZAI KSA_TIG; KSA_GLO KSA_LBR;
MAR_WID MAR_VER; MAR_MIL MAR_FUS;
NGA_ELE NGA_RAN; NGA_SHO NGA_REM;
URU_BOL URU_MAN; URU_VIO URU_FRA;
COL_VDL COL_POD; COL_EMB COL_CAR; COL_MEC COL_AZC;
CHI_CAC CHI_LEU; CHI_CAC CHI_CRU; CHI_LEU CHI_CRU;
BEL_BLZ BEL_MLV; BEL_BLZ BEL_CER; BEL_MLV BEL_ROU; BEL_GVA BEL_BUF;
"""
