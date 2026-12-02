#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Gera os JSON de data/ (países, ligas, times, competições, características e pools de nomes).
Uso: python3 tools/data_gen/gen_world_data.py
Os JSON gerados são a fonte lida pelo jogo (GameData). Para mudar dados, edite este diretório e rode de novo.
"""
import json, math, os, sys, zlib

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.abspath(os.path.join(HERE, "..", ".."))
sys.path.insert(0, HERE)
from names_data import POOLS, BANNED  # noqa: E402
from teams_data import COLORS, LEAGUE_TEAMS, STATE_ONLY, RIVALS  # noqa: E402

DATA = os.path.join(ROOT, "data")


def h(text):
    return zlib.crc32(text.encode("utf-8")) & 0xFFFFFFFF


# ----------------------------------------------------------------------------------------------- países
# id, nome, adjetivo, confederação, continente, cores da bandeira, rating seleção, pools [(pool, peso)], extra
COUNTRIES = [
 ("BRA", "Brasil", "brasileiro", "CONMEBOL", "america_sul", ["#009c3b", "#ffdf00", "#002776"], 85, [("pt_br", 1)], {}),
 ("ARG", "Argentina", "argentino", "CONMEBOL", "america_sul", ["#74acdf", "#ffffff", "#f6b40e"], 86, [("es_rio", 1)], {}),
 ("URU", "Uruguai", "uruguaio", "CONMEBOL", "america_sul", ["#7b9fd4", "#ffffff", "#fcd116"], 80, [("es_rio", 1)],
  {"skin": [20, 26, 22, 13, 7, 4, 3, 3, 1, 1]}),
 ("COL", "Colômbia", "colombiano", "CONMEBOL", "america_sul", ["#fcd116", "#003893", "#ce1126"], 80, [("es_latam", 1)],
  {"skin": [2, 5, 10, 14, 17, 16, 13, 11, 7, 5]}),
 ("CHI", "Chile", "chileno", "CONMEBOL", "america_sul", ["#d52b1e", "#ffffff", "#0039a6"], 73, [("es_latam", 1)],
  {"skin": [10, 18, 24, 22, 14, 7, 3, 1, 1, 0]}),
 ("MEX", "México", "mexicano", "CONCACAF", "america_norte", ["#006847", "#ffffff", "#ce1126"], 76, [("es_latam", 1)], {}),
 ("USA", "Estados Unidos", "norte-americano", "CONCACAF", "america_norte", ["#b22234", "#ffffff", "#3c3b6e"], 76,
  [("en", 0.65), ("es_latam", 0.22), ("ng", 0.13)], {}),
 ("ENG", "Inglaterra", "inglês", "UEFA", "europa", ["#ffffff", "#ce1124", "#ffffff"], 85, [("en", 0.82), ("ng", 0.12), ("af_fr", 0.06)], {}),
 ("ESP", "Espanha", "espanhol", "UEFA", "europa", ["#aa151b", "#f1bf00", "#aa151b"], 87, [("es_es", 0.88), ("af_fr", 0.06), ("es_latam", 0.06)], {}),
 ("ITA", "Itália", "italiano", "UEFA", "europa", ["#009246", "#ffffff", "#ce2b37"], 82, [("it", 0.9), ("af_fr", 0.05), ("ng", 0.05)], {}),
 ("GER", "Alemanha", "alemão", "UEFA", "europa", ["#000000", "#dd0000", "#ffce00"], 83, [("de", 0.78), ("tr", 0.08), ("ng", 0.07), ("balcas", 0.07)], {}),
 ("FRA", "França", "francês", "UEFA", "europa", ["#0055a4", "#ffffff", "#ef4135"], 86, [("fr", 0.62), ("af_fr", 0.28), ("ar_magreb", 0.10)], {}),
 ("POR", "Portugal", "português", "UEFA", "europa", ["#006600", "#ff0000", "#ffcc00"], 84, [("pt_pt", 0.86), ("af_fr", 0.08), ("pt_br", 0.06)], {}),
 ("NED", "Holanda", "holandês", "UEFA", "europa", ["#ae1c28", "#ffffff", "#21468b"], 82, [("nl", 0.8), ("ng", 0.12), ("ar_magreb", 0.08)], {}),
 ("BEL", "Bélgica", "belga", "UEFA", "europa", ["#000000", "#fae042", "#ed2939"], 80, [("nl", 0.45), ("fr", 0.3), ("af_fr", 0.15), ("ar_magreb", 0.1)], {}),
 ("JPN", "Japão", "japonês", "AFC", "asia", ["#ffffff", "#bc002d", "#ffffff"], 77, [("ja", 1)], {}),
 ("KOR", "Coreia do Sul", "sul-coreano", "AFC", "asia", ["#ffffff", "#cd2e3a", "#0047a0"], 75, [("ko", 1)], {}),
 ("KSA", "Arábia Saudita", "saudita", "AFC", "asia", ["#006c35", "#ffffff", "#006c35"], 70, [("ar_golfo", 1)], {}),
 ("MAR", "Marrocos", "marroquino", "CAF", "africa", ["#c1272d", "#006233", "#c1272d"], 79, [("ar_magreb", 1)], {}),
 ("NGA", "Nigéria", "nigeriano", "CAF", "africa", ["#008751", "#ffffff", "#008751"], 76, [("ng", 1)], {}),
 # ---- só seleções (35)
 ("ECU", "Equador", "equatoriano", "CONMEBOL", "america_sul", ["#ffd100", "#034ea2", "#ef3340"], 76, [("es_latam", 1)],
  {"skin": [1, 3, 7, 12, 15, 16, 15, 13, 10, 8]}),
 ("PAR", "Paraguai", "paraguaio", "CONMEBOL", "america_sul", ["#d52b1e", "#ffffff", "#0038a8"], 74, [("es_latam", 1)], {}),
 ("PER", "Peru", "peruano", "CONMEBOL", "america_sul", ["#d91023", "#ffffff", "#d91023"], 71, [("es_latam", 1)], {}),
 ("VEN", "Venezuela", "venezuelano", "CONMEBOL", "america_sul", ["#ffcc00", "#00247d", "#cf142b"], 70, [("es_latam", 1)], {}),
 ("BOL", "Bolívia", "boliviano", "CONMEBOL", "america_sul", ["#d52b1e", "#f9e300", "#007934"], 64, [("es_latam", 1)], {}),
 ("CAN", "Canadá", "canadense", "CONCACAF", "america_norte", ["#ff0000", "#ffffff", "#ff0000"], 74, [("en", 0.72), ("af_fr", 0.12), ("ng", 0.1), ("fr", 0.06)], {}),
 ("CRC", "Costa Rica", "costarriquenho", "CONCACAF", "america_norte", ["#002b7f", "#ffffff", "#ce1126"], 68, [("es_latam", 1)], {}),
 ("PAN", "Panamá", "panamenho", "CONCACAF", "america_norte", ["#da121a", "#ffffff", "#072357"], 68, [("es_latam", 1)],
  {"skin": [0, 1, 3, 6, 10, 14, 18, 20, 16, 12]}),
 ("JAM", "Jamaica", "jamaicano", "CONCACAF", "america_norte", ["#009b3a", "#fed100", "#000000"], 66, [("en", 1)],
  {"skin": [0, 0, 0, 1, 2, 4, 10, 25, 32, 26], "texture": {"liso": 2, "ondulado": 3, "cacheado": 10, "crespo": 85}}),
 ("HON", "Honduras", "hondurenho", "CONCACAF", "america_norte", ["#0073cf", "#ffffff", "#0073cf"], 65, [("es_latam", 1)],
  {"skin": [0, 2, 6, 12, 16, 18, 16, 14, 10, 6]}),
 ("CRO", "Croácia", "croata", "UEFA", "europa", ["#ff0000", "#ffffff", "#171796"], 80, [("balcas", 1)], {}),
 ("SRB", "Sérvia", "sérvio", "UEFA", "europa", ["#c6363c", "#0c4076", "#ffffff"], 75, [("balcas", 1)], {}),
 ("SUI", "Suíça", "suíço", "UEFA", "europa", ["#ff0000", "#ffffff", "#ff0000"], 77, [("de", 0.55), ("fr", 0.2), ("balcas", 0.15), ("af_fr", 0.1)], {}),
 ("DEN", "Dinamarca", "dinamarquês", "UEFA", "europa", ["#c60c30", "#ffffff", "#c60c30"], 78, [("nordico", 0.92), ("af_fr", 0.08)], {}),
 ("POL", "Polônia", "polonês", "UEFA", "europa", ["#ffffff", "#dc143c", "#ffffff"], 75, [("eslavo", 1)], {}),
 ("AUT", "Áustria", "austríaco", "UEFA", "europa", ["#ed2939", "#ffffff", "#ed2939"], 77, [("de", 0.82), ("balcas", 0.12), ("tr", 0.06)], {}),
 ("SWE", "Suécia", "sueco", "UEFA", "europa", ["#006aa7", "#fecc00", "#006aa7"], 75, [("nordico", 0.82), ("balcas", 0.1), ("af_fr", 0.08)], {}),
 ("NOR", "Noruega", "norueguês", "UEFA", "europa", ["#ba0c2f", "#ffffff", "#00205b"], 77, [("nordico", 0.9), ("af_fr", 0.1)], {}),
 ("TUR", "Turquia", "turco", "UEFA", "europa", ["#e30a17", "#ffffff", "#e30a17"], 77, [("tr", 1)], {}),
 ("SCO", "Escócia", "escocês", "UEFA", "europa", ["#005eb8", "#ffffff", "#005eb8"], 72, [("en", 0.95), ("ng", 0.05)],
  {"hair": {"castanho": 24, "castanho_claro": 20, "ruivo": 14, "loiro": 14, "castanho_escuro": 20, "preto": 8}}),
 ("UKR", "Ucrânia", "ucraniano", "UEFA", "europa", ["#0057b7", "#ffd700", "#0057b7"], 74, [("eslavo", 1)], {}),
 ("IRN", "Irã", "iraniano", "AFC", "asia", ["#239f40", "#ffffff", "#da0000"], 73, [("fa", 1)], {}),
 ("AUS", "Austrália", "australiano", "AFC", "oceania", ["#00008b", "#ffffff", "#ff0000"], 72, [("en", 0.82), ("balcas", 0.12), ("af_fr", 0.06)], {}),
 ("QAT", "Catar", "catariano", "AFC", "asia", ["#8a1538", "#ffffff", "#8a1538"], 67, [("ar_golfo", 0.85), ("af_fr", 0.15)], {}),
 ("IRQ", "Iraque", "iraquiano", "AFC", "asia", ["#ce1126", "#ffffff", "#000000"], 67, [("ar_golfo", 1)], {}),
 ("UZB", "Uzbequistão", "uzbeque", "AFC", "asia", ["#0099b5", "#ffffff", "#1eb53a"], 69, [("fa", 1)], {}),
 ("UAE", "Emirados Árabes", "emiradense", "AFC", "asia", ["#00732f", "#ffffff", "#ff0000"], 65, [("ar_golfo", 1)], {}),
 ("SEN", "Senegal", "senegalês", "CAF", "africa", ["#00853f", "#fdef42", "#e31b23"], 77, [("af_fr", 1)], {}),
 ("EGY", "Egito", "egípcio", "CAF", "africa", ["#ce1126", "#ffffff", "#000000"], 74, [("ar_golfo", 1)],
  {"skin": [0, 2, 6, 14, 20, 22, 16, 11, 6, 3]}),
 ("CIV", "Costa do Marfim", "marfinense", "CAF", "africa", ["#f77f00", "#ffffff", "#009e60"], 75, [("af_fr", 1)], {}),
 ("CMR", "Camarões", "camaronês", "CAF", "africa", ["#007a5e", "#ce1126", "#fcd116"], 73, [("af_fr", 1)], {}),
 ("GHA", "Gana", "ganês", "CAF", "africa", ["#ce1126", "#fcd116", "#006b3f"], 72, [("ng", 1)], {}),
 ("ALG", "Argélia", "argelino", "CAF", "africa", ["#006233", "#ffffff", "#d21034"], 74, [("ar_magreb", 1)], {}),
 ("TUN", "Tunísia", "tunisiano", "CAF", "africa", ["#e70013", "#ffffff", "#e70013"], 71, [("ar_magreb", 1)], {}),
 ("RSA", "África do Sul", "sul-africano", "CAF", "africa", ["#007749", "#ffb612", "#de3831"], 69, [("af_sul", 1)], {}),
]

# ----------------------------------------------------------------------------------------------- ligas
TB_BRA = ["points", "wins", "goal_diff", "goals_for", "h2h"]
TB_ENG = ["points", "goal_diff", "goals_for", "h2h"]
TB_ESP = ["points", "h2h", "goal_diff", "goals_for"]
TB_STD = ["points", "goal_diff", "goals_for", "wins", "h2h"]

# id, país, nome, tier, calendário, formato, promo, rebaixa, prestígio, riqueza, salário, estrangeiros, desempate
LEAGUES = [
 ("BRA_1", "BRA", "Campeonato Brasileiro Série A", 1, "anual", {"type": "round_robin", "legs": 2, "window": [14, 49], "limit": [12, 51]},
  0, 4, 4, 3.5, 0.6, (0.12, {"ARG": 3, "URU": 3, "COL": 3, "ECU": 2, "PAR": 2, "CHI": 1, "VEN": 1, "PER": 1, "POR": 1}), TB_BRA),
 ("BRA_2", "BRA", "Campeonato Brasileiro Série B", 2, "anual", {"type": "round_robin", "legs": 2, "window": [14, 47], "limit": [12, 50]},
  4, 0, 2, 1.0, 0.18, (0.06, {"ARG": 2, "URU": 2, "PAR": 2, "COL": 1, "VEN": 1}), TB_BRA),
 ("ENG_1", "ENG", "Primeira Liga Inglesa", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 3, 5, 9.0, 1.8, (0.62, {"FRA": 4, "ESP": 3, "POR": 3, "BRA": 4, "ARG": 3, "NED": 3, "BEL": 3, "GER": 3, "NGA": 2, "SEN": 2, "CIV": 2,
   "GHA": 2, "SCO": 2, "DEN": 2, "NOR": 1, "SWE": 1, "CRO": 1, "SRB": 1, "SUI": 1, "ITA": 1, "URU": 1, "COL": 1, "JPN": 1, "KOR": 1,
   "USA": 1, "MAR": 1, "EGY": 1, "CMR": 1, "POL": 1, "UKR": 1, "TUR": 1, "ALG": 1, "JAM": 1, "AUS": 1, "CAN": 1, "ECU": 1, "PAR": 1}), TB_ENG),
 ("ENG_2", "ENG", "Segunda Divisão Inglesa", 2, "europeu",
  {"type": "round_robin", "legs": 2, "window": [32, 71], "limit": [31, 71],
   "playoff": {"name": "Playoffs de acesso", "from": 3, "to": 6, "legs": 2, "final_legs": 1, "window": [71, 73], "decides": "promotion"}},
  2, 0, 3, 2.5, 0.6, (0.4, {"SCO": 4, "NED": 1, "FRA": 1, "NGA": 2, "GHA": 2, "JAM": 2, "USA": 1, "DEN": 1, "NOR": 1, "SWE": 1, "AUS": 1,
   "CAN": 1, "POL": 1, "CIV": 1, "SEN": 1, "POR": 1, "ESP": 1, "BEL": 1, "IRN": 1}), TB_ENG),
 ("ESP_1", "ESP", "Liga Espanhola", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 0, 5, 6.0, 1.4, (0.35, {"FRA": 3, "BRA": 3, "ARG": 3, "URU": 2, "POR": 2, "MAR": 2, "COL": 1, "NED": 1, "BEL": 1, "GER": 1, "CRO": 1,
   "SRB": 1, "NGA": 1, "SEN": 1, "CIV": 1, "GHA": 1, "ITA": 1, "VEN": 1, "ECU": 1, "PAR": 1, "JPN": 1, "TUR": 1, "ALG": 1, "CMR": 1}), TB_ESP),
 ("ITA_1", "ITA", "Campeonato Italiano", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 0, 5, 5.0, 1.3, (0.55, {"FRA": 3, "BRA": 3, "ARG": 3, "SRB": 2, "CRO": 2, "NED": 2, "BEL": 2, "POR": 1, "ESP": 1, "GER": 1, "SUI": 1,
   "DEN": 2, "SWE": 1, "NOR": 1, "POL": 2, "NGA": 2, "SEN": 2, "CIV": 1, "GHA": 1, "MAR": 1, "URU": 2, "COL": 1, "USA": 1, "TUR": 1,
   "UKR": 1, "AUT": 1, "ALG": 1, "CMR": 1, "KOR": 1, "JPN": 1}), TB_ESP),
 ("GER_1", "GER", "Liga Alemã", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 0, 5, 6.0, 1.3, (0.5, {"AUT": 3, "SUI": 3, "FRA": 3, "NED": 2, "DEN": 2, "POL": 2, "CRO": 2, "SRB": 1, "BRA": 1, "JPN": 2, "KOR": 1,
   "USA": 2, "BEL": 1, "ESP": 1, "POR": 1, "SWE": 1, "NOR": 1, "CIV": 1, "GHA": 1, "NGA": 1, "SEN": 1, "CMR": 1, "TUR": 2, "MAR": 1,
   "UKR": 1, "CAN": 1, "ALG": 1, "ECU": 1}), TB_STD),
 ("FRA_1", "FRA", "Liga Francesa", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 0, 4, 4.0, 1.1, (0.45, {"SEN": 3, "CIV": 3, "CMR": 2, "MAR": 2, "ALG": 2, "TUN": 1, "BRA": 2, "ARG": 1, "POR": 2, "BEL": 2, "NED": 1,
   "ESP": 1, "ITA": 1, "GER": 1, "SUI": 1, "NGA": 1, "GHA": 1, "CRO": 1, "SRB": 1, "DEN": 1, "NOR": 1, "USA": 1, "JPN": 1, "KOR": 1,
   "COL": 1, "URU": 1, "EGY": 1}), TB_STD),
 ("POR_1", "POR", "Liga Portuguesa", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 0, 4, 2.5, 0.6, (0.55, {"BRA": 6, "ARG": 2, "URU": 2, "COL": 2, "ESP": 2, "FRA": 1, "MEX": 1, "CIV": 1, "NGA": 1, "GHA": 1, "SEN": 1,
   "MAR": 1, "SRB": 1, "CRO": 1, "NED": 1, "BEL": 1, "JPN": 1, "ECU": 1, "PAR": 1, "VEN": 1, "UKR": 1, "POL": 1, "DEN": 1, "SWE": 1,
   "NOR": 1, "CMR": 1}), TB_ESP),
 ("NED_1", "NED", "Liga Holandesa", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [32, 72], "limit": [31, 73]},
  0, 0, 3, 2.5, 0.6, (0.4, {"BEL": 3, "DEN": 2, "NOR": 2, "SWE": 2, "GER": 2, "MAR": 2, "NGA": 1, "GHA": 1, "CIV": 1, "SEN": 1, "BRA": 1,
   "ARG": 1, "MEX": 1, "USA": 1, "JPN": 1, "KOR": 1, "POL": 1, "CRO": 1, "SRB": 1, "TUR": 1, "AUT": 1, "SUI": 1, "ECU": 1, "ENG": 1,
   "FRA": 1, "ESP": 1, "POR": 1}), TB_STD),
 ("BEL_1", "BEL", "Liga Belga", 1, "europeu",
  {"type": "round_robin", "legs": 2, "window": [32, 63], "limit": [31, 64],
   "championship": {"name": "Playoff do título", "teams": 6, "legs": 2, "carry": 0.5, "window": [64, 74]}},
  0, 0, 3, 2.0, 0.55, (0.45, {"FRA": 3, "NED": 3, "NGA": 2, "GHA": 2, "CIV": 2, "SEN": 2, "CMR": 2, "MAR": 2, "JPN": 2, "DEN": 1,
   "NOR": 1, "SWE": 1, "GER": 1, "POL": 1, "CRO": 1, "SRB": 1, "BRA": 1, "ARG": 1, "USA": 1, "KOR": 1, "ESP": 1, "POR": 1, "UKR": 1,
   "ALG": 1, "TUN": 1, "AUT": 1, "SUI": 1}), TB_STD),
 ("ARG_1", "ARG", "Liga Profissional Argentina", 1, "anual",
  {"type": "groups_playoff", "group_by": "zone", "group_names": ["Zona A", "Zona B"], "legs": 2, "window": [5, 44], "limit": [4, 45],
   "playoff": {"name": "Fase final", "per_group": 4, "pairing": "zone_cross", "legs": 1, "window": [45, 50]}, "order": "aggregate"},
  0, 0, 3, 1.2, 0.3, (0.1, {"URU": 3, "PAR": 3, "COL": 2, "CHI": 2, "VEN": 1, "ECU": 1, "PER": 1, "BOL": 1}), TB_STD),
 ("MEX_1", "MEX", "Liga Mexicana", 1, "europeu",
  {"type": "apertura_clausura", "legs": 1, "playoff_teams": 8, "playoff_legs": 2,
   "windows": [[28, 44], [45, 50], [53, 68], [69, 73]], "order": "aggregate"},
  0, 0, 3, 2.5, 0.6, (0.3, {"ARG": 4, "COL": 3, "URU": 2, "CHI": 1, "ECU": 2, "PAR": 2, "USA": 1, "BRA": 1, "ESP": 1, "VEN": 1, "PER": 1,
   "CRC": 1, "PAN": 1, "HON": 1}), TB_STD),
 ("USA_1", "USA", "Liga Norte-Americana", 1, "anual",
  {"type": "groups_playoff", "group_by": "conf", "group_names": ["Conferência Leste", "Conferência Oeste"], "legs": 2,
   "window": [8, 42], "limit": [7, 43],
   "playoff": {"name": "Playoffs", "per_group": 4, "pairing": "conference", "legs": 1, "window": [43, 48]}, "order": "aggregate"},
  0, 0, 3, 3.0, 0.8, (0.45, {"CAN": 2, "MEX": 2, "ARG": 3, "COL": 2, "URU": 1, "BRA": 1, "ENG": 2, "GER": 1, "FRA": 1, "ESP": 1, "JAM": 2,
   "CRC": 1, "PAN": 1, "HON": 1, "GHA": 1, "NGA": 1, "SEN": 1, "ECU": 1, "PAR": 1, "VEN": 1, "JPN": 1, "KOR": 1, "NOR": 1, "DEN": 1,
   "SWE": 1, "SCO": 1, "AUS": 1, "POL": 1}), TB_STD),
 ("JPN_1", "JPN", "Liga Japonesa", 1, "anual", {"type": "round_robin", "legs": 2, "window": [7, 49], "limit": [6, 50]},
  0, 0, 2, 2.0, 0.5, (0.12, {"BRA": 5, "KOR": 3, "AUS": 1, "ESP": 1, "NED": 1}), TB_STD),
 ("KOR_1", "KOR", "Liga Coreana", 1, "anual", {"type": "round_robin", "legs": 3, "window": [9, 47], "limit": [8, 48]},
  0, 0, 2, 1.3, 0.4, (0.1, {"BRA": 4, "AUS": 1, "JPN": 1, "UZB": 1, "COL": 1}), TB_STD),
 ("KSA_1", "KSA", "Liga Saudita", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [33, 73], "limit": [32, 74]},
  0, 0, 3, 6.0, 1.9, (0.4, {"BRA": 4, "POR": 2, "FRA": 2, "ESP": 1, "ARG": 1, "COL": 1, "MAR": 2, "ALG": 1, "EGY": 2, "SEN": 2, "NGA": 1,
   "CIV": 1, "CMR": 1, "CRO": 1, "SRB": 1, "NED": 1, "BEL": 1, "ENG": 1, "GER": 1, "ITA": 1, "URU": 1, "TUN": 1, "IRQ": 1, "UZB": 1,
   "QAT": 1, "UAE": 1, "IRN": 1}), TB_STD),
 ("MAR_1", "MAR", "Liga Marroquina", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [35, 74], "limit": [33, 75]},
  0, 0, 2, 0.8, 0.25, (0.12, {"ALG": 1, "TUN": 1, "SEN": 2, "CIV": 2, "CMR": 1, "NGA": 1, "GHA": 1, "EGY": 1, "RSA": 1}), TB_STD),
 ("NGA_1", "NGA", "Liga Nigeriana", 1, "europeu", {"type": "round_robin", "legs": 2, "window": [36, 74], "limit": [34, 75]},
  0, 0, 1, 0.3, 0.08, (0.05, {"GHA": 3, "CMR": 1, "CIV": 1, "RSA": 1}), TB_STD),
 ("URU_1", "URU", "Campeonato Uruguaio", 1, "anual", {"type": "round_robin", "legs": 2, "window": [6, 47], "limit": [5, 49]},
  0, 0, 2, 0.8, 0.25, (0.08, {"ARG": 3, "PAR": 1, "COL": 1, "BRA": 1, "VEN": 1}), TB_STD),
 ("COL_1", "COL", "Liga Colombiana", 1, "anual",
  {"type": "apertura_clausura", "legs": 1, "playoff_teams": 8, "playoff_legs": 2,
   "windows": [[3, 17], [18, 22], [29, 45], [46, 50]], "order": "aggregate"},
  0, 0, 2, 0.9, 0.25, (0.08, {"ARG": 2, "URU": 1, "VEN": 2, "ECU": 1, "PAR": 1, "PER": 1}), TB_STD),
 ("CHI_1", "CHI", "Campeonato Chileno", 1, "anual", {"type": "round_robin", "legs": 2, "window": [6, 48], "limit": [5, 50]},
  0, 0, 2, 0.8, 0.25, (0.15, {"ARG": 4, "URU": 2, "COL": 2, "PAR": 1, "VEN": 2, "PER": 1, "ECU": 1}), TB_STD),
]

YOUTH_BASE = {"BRA": 75, "ARG": 74, "POR": 72, "NED": 74, "FRA": 72, "ESP": 72, "URU": 70, "COL": 66, "BEL": 70, "GER": 68,
              "ENG": 66, "ITA": 64, "NGA": 66, "MAR": 62, "JPN": 60, "KOR": 60, "MEX": 60, "USA": 58, "CHI": 60, "KSA": 50}

PATTERNS = {"L": "liso", "V": "listras_verticais", "H": "listras_horizontais", "D": "faixa_diagonal", "M": "meio_a_meio", "A": "aros"}
STYPES = {"A": "arena_moderna", "C": "estadio_classico", "P": "estadio_pequeno"}


def luminance(hexc):
    r, g, b = int(hexc[1:3], 16), int(hexc[3:5], 16), int(hexc[5:7], 16)
    return 0.299 * r + 0.587 * g + 0.114 * b


def parse_team(line, country, league_id, league_meta):
    parts = line.split("|")
    sht, name, city, cols, pat, rating, sname, cap, stype = parts[:9]
    extra = {}
    if len(parts) > 9 and parts[9].strip():
        for kv in parts[9].split(";"):
            k, v = kv.split("=")
            extra[k.strip()] = v.strip()
    c = [COLORS[x] for x in cols.split(",")]
    rating = int(rating)
    tid = f"{country}_{sht}"
    if "p" in extra:
        prestige = int(extra["p"])
    else:
        prestige = 5 if rating >= 84 else 4 if rating >= 79 else 3 if rating >= 72 else 2 if rating >= 65 else 1
    wealth = league_meta.get("wealth", 0.5)
    budget = int(round(wealth * 1.2e6 * math.exp(0.11 * (rating - 60)) / 1e5)) * 100000
    yb = YOUTH_BASE.get(country, 55)
    youth = max(35, min(90, int(round(yb + (rating - 70) * 0.4 + (h(tid) % 11) - 5))))
    # uniforme reserva: contraste com o principal
    if luminance(c[0]) > 170:
        away = {"primary": c[1] if luminance(c[1]) < 140 else "#1a1a2e", "secondary": "#ffffff", "accent": c[0]}
    else:
        away = {"primary": "#ffffff", "secondary": c[0], "accent": c[1] if c[1] != "#ffffff" else c[2]}
    t = {
        "id": tid, "name": name, "short": sht[:3].upper(), "country_id": extra.get("country", country),
        "league_id": league_id, "city": city,
        "colors": {"primary": c[0], "secondary": c[1], "accent": c[2]},
        "away_colors": away,
        "kit_pattern": PATTERNS[pat], "rating": rating, "prestige": prestige,
        "stadium": {"name": sname, "capacity": int(cap), "type": STYPES[stype]},
        "budget": budget, "youth_rating": youth, "rival_ids": [],
    }
    if "state" in extra:
        t["state"] = extra["state"]
    if "zone" in extra:
        t["zone"] = extra["zone"]
    if "conf" in extra:
        t["conf"] = extra["conf"]
    return t


def build_teams_and_leagues():
    teams, leagues = [], []
    for (lid, cid, lname, tier, cal, fmt, promo, releg, prestige, wealth, wagef, foreign, tb) in LEAGUES:
        meta = {"wealth": wealth}
        ids = []
        for line in LEAGUE_TEAMS[lid].strip().splitlines():
            t = parse_team(line.strip(), cid, lid, meta)
            teams.append(t)
            ids.append(t["id"])
        lg = {
            "id": lid, "country_id": cid, "name": lname, "tier": tier, "teams": ids, "calendar": cal,
            "format": fmt, "promotion": promo, "relegation": releg, "points": {"win": 3, "draw": 1},
            "tiebreakers": tb, "prestige": prestige, "wealth": wealth, "wage_factor": wagef,
            "foreign_share": foreign[0], "foreign_pool": foreign[1],
        }
        leagues.append(lg)
    meta = {"wealth": 0.25}
    for line in STATE_ONLY.strip().splitlines():
        t = parse_team(line.strip(), "BRA", "", meta)
        teams.append(t)
    by_id = {t["id"]: t for t in teams}
    for pair in RIVALS.replace("\n", " ").split(";"):
        pair = pair.strip()
        if not pair:
            continue
        a, b = pair.split()
        assert a in by_id and b in by_id, pair
        if b not in by_id[a]["rival_ids"]:
            by_id[a]["rival_ids"].append(b)
        if a not in by_id[b]["rival_ids"]:
            by_id[b]["rival_ids"].append(a)
    return teams, leagues


# ----------------------------------------------------------------------------------------------- competições
QUAL_DATES = [[11, 3], [11, 6], [36, 3], [36, 6], [41, 3], [41, 6], [46, 3], [46, 6], [63, 3], [63, 6],
              [75, 3], [75, 6], [88, 3], [88, 6], [93, 3], [93, 6], [98, 3], [98, 6]]


def ko(rounds, pairing="draw", **kw):
    st = {"type": "knockout", "pairing": pairing, "rounds": rounds}
    st.update(kw)
    return st


def r(legs, *dates):
    return {"legs": legs, "dates": [list(d) for d in dates]}


EU_CUP = {"64": r(1, (35, 2)), "32": r(1, (44, 2)), "16": r(1, (52, 2)), "8": r(1, (58, 2)), "4": r(1, (65, 2)), "2": r(1, (71, 5))}
AN_CUP = {"64": r(1, (9, 2)), "32": r(1, (13, 2)), "16": r(1, (16, 2)), "8": r(1, (19, 2)), "4": r(1, (33, 2)), "2": r(1, (37, 5))}
AN_CUP_ALT = {"64": r(1, (10, 2)), "32": r(1, (13, 2)), "16": r(1, (19, 2)), "8": r(1, (22, 2)), "4": r(1, (33, 2)), "2": r(1, (37, 5))}

CUP_NAMES = {
 "ENG": ("ENG_CUP", "Copa da Inglaterra"), "ESP": ("ESP_CUP", "Copa da Espanha"), "ITA": ("ITA_CUP", "Copa da Itália"),
 "GER": ("GER_CUP", "Copa da Alemanha"), "FRA": ("FRA_CUP", "Copa da França"), "POR": ("POR_CUP", "Copa de Portugal"),
 "NED": ("NED_CUP", "Copa da Holanda"), "BEL": ("BEL_CUP", "Copa da Bélgica"), "KSA": ("KSA_CUP", "Copa da Arábia"),
 "MAR": ("MAR_CUP", "Copa do Trono Marroquino"), "NGA": ("NGA_CUP", "Copa da Federação Nigeriana"),
 "ARG": ("ARG_CUP", "Copa Argentina"), "USA": ("USA_CUP", "Copa Aberta dos EUA"), "JPN": ("JPN_CUP", "Copa do Japão"),
 "KOR": ("KOR_CUP", "Copa da Coreia"), "URU": ("URU_CUP", "Copa do Uruguai"), "COL": ("COL_CUP", "Copa Colômbia"),
 "CHI": ("CHI_CUP", "Copa Chile"),
}

STATE_COMPS = [
 ("EST_SP", "Campeonato Paulista", "SP"), ("EST_RJ", "Campeonato Carioca", "RJ"),
 ("EST_MG", "Campeonato Mineiro", "MG"), ("EST_RS", "Campeonato Gaúcho", "RS"),
]
NORDESTE_STATES = ["BA", "CE", "PE", "AL"]


def build_competitions(teams, leagues):
    league_by_id = {l["id"]: l for l in leagues}
    comps = []
    # ---------------------------------------------------- copas nacionais
    bra_extras = [t["id"] for t in teams if t["league_id"] == "" and t["country_id"] == "BRA"]
    comps.append({
        "id": "BRA_CUP", "name": "Copa do Brasil", "short": "CDB", "type": "cup", "scope": "national", "country_id": "BRA",
        "calendar": "anual", "years": {"every": 1}, "create_week": 4, "prestige": 4,
        "participants": [{"league": "BRA_1", "all": True}, {"league": "BRA_2", "all": True}, {"teams": bra_extras}],
        "stages": [ko({"64": r(1, (6, 2)), "32": r(1, (10, 2)), "16": r(2, (16, 2), (19, 2)), "8": r(2, (33, 2), (37, 2)),
                       "4": r(2, (39, 2), (42, 2)), "2": r(2, (43, 2), (44, 2))}, "draw", redraw=True, name="Mata-mata")],
        "calendar_window": [6, 44],
    })
    for l in leagues:
        cid = l["country_id"]
        if l["tier"] != 1 or cid not in CUP_NAMES:
            continue
        cup_id, cup_name = CUP_NAMES[cid]
        parts = [{"league": l["id"], "all": True}]
        if cid == "ENG":
            parts.append({"league": "ENG_2", "all": True})
        if l["calendar"] == "europeu":
            rounds = json.loads(json.dumps(EU_CUP))
            if cid == "ESP":
                rounds["4"] = r(2, (61, 2), (65, 2))
            cal, cw = "europeu", 31
        else:
            rounds = json.loads(json.dumps(AN_CUP_ALT if cid == "USA" else AN_CUP))
            cal, cw = "anual", 6
        comps.append({
            "id": cup_id, "name": cup_name, "short": cup_id[:3] + "C", "type": "cup", "scope": "national", "country_id": cid,
            "calendar": cal, "years": {"every": 1}, "create_week": cw, "prestige": 3,
            "participants": parts, "stages": [ko(rounds, "draw", redraw=True, name="Mata-mata", neutral_final=True)],
        })
    comps.append({
        "id": "ENG_LCUP", "name": "Copa da Liga Inglesa", "short": "CLI", "type": "cup", "scope": "national", "country_id": "ENG",
        "calendar": "europeu", "years": {"every": 1}, "create_week": 32, "prestige": 2,
        "participants": [{"league": "ENG_1", "all": True}, {"league": "ENG_2", "all": True}],
        "stages": [ko({"64": r(1, (34, 2)), "32": r(1, (39, 2)), "16": r(1, (42, 2)), "8": r(1, (47, 2)),
                       "4": r(2, (53, 2), (57, 2)), "2": r(1, (61, 5))}, "draw", redraw=True, name="Mata-mata", neutral_final=True)],
    })
    # ---------------------------------------------------- estaduais e regional
    for cid_, name, uf in STATE_COMPS:
        ids = [t["id"] for t in teams if t.get("state") == uf]
        comps.append({
            "id": cid_, "name": name, "short": cid_[-2:], "type": "state", "scope": "state", "country_id": "BRA", "state": uf,
            "calendar": "anual", "years": {"every": 1}, "create_week": 1, "prestige": 2, "tiebreakers": TB_BRA,
            "participants": [{"teams": ids}],
            "stages": [{"type": "league", "name": "Primeira fase", "legs": 1, "auto": True, "window": [2, 10]},
                       ko({"4": {"legs": 1}, "2": {"legs": 2}}, "seeded", name="Fase final", auto=True, window=[9, 13],
                          entrants=[{"prev_range": [1, 4]}])],
        })
    ne = [t["id"] for t in teams if t.get("state") in NORDESTE_STATES]
    comps.append({
        "id": "REG_NE", "name": "Copa do Nordeste", "short": "CNE", "type": "state", "scope": "regional", "country_id": "BRA",
        "calendar": "anual", "years": {"every": 1}, "create_week": 1, "prestige": 2, "tiebreakers": TB_BRA,
        "participants": [{"teams": ne}],
        "stages": [{"type": "league", "name": "Fase de grupos", "legs": 1, "auto": True, "window": [2, 10]},
                   ko({"4": {"legs": 1}, "2": {"legs": 2}}, "seeded", name="Fase final", auto=True, window=[9, 13],
                      entrants=[{"prev_range": [1, 4]}])],
    })
    # ---------------------------------------------------- supercopas
    comps.append({"id": "BRA_SC", "name": "Supercopa do Brasil", "short": "SCB", "type": "supercup", "scope": "national",
                  "country_id": "BRA", "calendar": "anual", "years": {"every": 1}, "create_week": 3, "prestige": 2,
                  "participants": [{"champion": "BRA_1", "fallback_league": "BRA_1"},
                                   {"champion": "BRA_CUP", "fallback_league": "BRA_1"}],
                  "stages": [ko({"2": r(1, (5, 5))}, "seeded", name="Final", neutral_final=True)]})
    for cid, lid in [("ENG", "ENG_1"), ("GER", "GER_1"), ("FRA", "FRA_1"), ("POR", "POR_1"), ("NED", "NED_1")]:
        cup = CUP_NAMES[cid][0]
        names = {"ENG": "Escudo da Comunidade", "GER": "Supercopa da Alemanha", "FRA": "Troféu dos Campeões",
                 "POR": "Supertaça de Portugal", "NED": "Supercopa da Holanda"}
        comps.append({"id": cid + "_SC", "name": names[cid], "short": cid[:2] + "S", "type": "supercup", "scope": "national",
                      "country_id": cid, "calendar": "europeu", "years": {"every": 1}, "create_week": 30, "prestige": 2,
                      "participants": [{"champion": lid, "fallback_league": lid}, {"champion": cup, "fallback_league": lid}],
                      "stages": [ko({"2": r(1, (31, 6))}, "seeded", name="Final", neutral_final=True)]})
    for cid, lid, nm, day in [("ESP", "ESP_1", "Supercopa da Espanha", 3), ("ITA", "ITA_1", "Supercopa da Itália", 4)]:
        cup = CUP_NAMES[cid][0]
        comps.append({"id": cid + "_SC", "name": nm, "short": cid[:2] + "S", "type": "supercup", "scope": "national",
                      "country_id": cid, "calendar": "europeu", "years": {"every": 1}, "create_week": 51, "prestige": 2,
                      "participants": [{"champion": lid, "fallback_league": lid}, {"runner_up": lid, "fallback_league": lid},
                                       {"champion": cup, "fallback_league": lid}, {"runner_up": cup, "fallback_league": lid}],
                      "stages": [ko({"4": r(1, (53, day)), "2": r(1, (54, day))}, "seeded", name="Final four", neutral_final=True,
                                    neutral_all=True)]})
    # ---------------------------------------------------- continentais (clubes)
    comps.append({
        "id": "CONT_SA1", "name": "Copa Continental da América do Sul", "short": "CCA", "type": "continental",
        "scope": "continental", "confederation": "CONMEBOL", "calendar": "anual", "years": {"every": 1}, "create_week": 12,
        "prestige": 5,
        "participants": [{"league": "BRA_1", "from": 1, "to": 7}, {"champion": "BRA_CUP", "fallback_league": "BRA_1"},
                         {"league": "ARG_1", "from": 1, "to": 7}, {"league": "COL_1", "from": 1, "to": 6},
                         {"league": "CHI_1", "from": 1, "to": 5}, {"league": "URU_1", "from": 1, "to": 6}],
        "stages": [{"type": "groups", "name": "Fase de grupos", "groups": 8, "legs": 2, "advance": 2,
                    "dates": [[14, 2], [15, 2], [17, 2], [18, 2], [20, 2], [21, 2]]},
                   ko({"16": r(2, (31, 2), (32, 2)), "8": r(2, (34, 2), (35, 2)), "4": r(2, (38, 2), (40, 2)), "2": r(1, (47, 5))},
                      "cross_draw", name="Mata-mata", neutral_final=True)],
        "calendar_window": [14, 47],
    })
    comps.append({
        "id": "CONT_SA2", "name": "Copa Sul-Americana de Clubes", "short": "CSA", "type": "continental",
        "scope": "continental", "confederation": "CONMEBOL", "calendar": "anual", "years": {"every": 1}, "create_week": 12,
        "prestige": 4, "exclude": ["CONT_SA1"],
        "participants": [{"league": "BRA_1", "from": 8, "to": 13}, {"league": "ARG_1", "from": 8, "to": 13},
                         {"league": "COL_1", "from": 7, "to": 12}, {"league": "CHI_1", "from": 6, "to": 12},
                         {"league": "URU_1", "from": 7, "to": 13}],
        "stages": [{"type": "groups", "name": "Fase de grupos", "groups": 8, "legs": 2, "advance": 1,
                    "dates": [[14, 3], [15, 3], [17, 3], [18, 3], [20, 3], [21, 3]]},
                   ko({"16": r(2, (29, 3), (30, 3))}, "cross_draw", name="Playoffs", max_rounds=1,
                      entrants=[{"stage": 0, "pos": [2]}, {"comp": "CONT_SA1", "stage": 0, "pos": [3]}]),
                   ko({"16": r(2, (31, 3), (32, 3)), "8": r(2, (34, 3), (35, 3)), "4": r(2, (38, 3), (40, 3)), "2": r(1, (45, 5))},
                      "cross_draw", name="Mata-mata", neutral_final=True,
                      entrants=[{"stage": 0, "pos": [1]}, {"stage_winners": 1}])],
        "calendar_window": [14, 45],
    })
    comps.append({
        "id": "CONT_NA", "name": "Copa dos Campeões da CONCACAF", "short": "CCN", "type": "continental",
        "scope": "continental", "confederation": "CONCACAF", "calendar": "anual", "years": {"every": 1}, "create_week": 5,
        "prestige": 3,
        "participants": [{"league": "MEX_1", "from": 1, "to": 8}, {"league": "USA_1", "from": 1, "to": 8}],
        "stages": [ko({"16": r(2, (7, 2), (9, 2)), "8": r(2, (12, 2), (14, 2)), "4": r(2, (16, 2), (18, 2)), "2": r(1, (21, 5))},
                      "seeded", name="Mata-mata")],
    })
    eu1_parts = [{"league": "ENG_1", "from": 1, "to": 6}, {"league": "ESP_1", "from": 1, "to": 6}, {"league": "ITA_1", "from": 1, "to": 5},
                 {"league": "GER_1", "from": 1, "to": 5}, {"league": "FRA_1", "from": 1, "to": 4}, {"league": "POR_1", "from": 1, "to": 4},
                 {"league": "NED_1", "from": 1, "to": 4}, {"league": "BEL_1", "from": 1, "to": 2}]
    swiss_dates = [[38, 2], [40, 2], [43, 2], [45, 2], [48, 2], [50, 2], [55, 2], [56, 2]]
    comps.append({
        "id": "CONT_EU1", "name": "Taça dos Campeões da Europa", "short": "TCE", "type": "continental", "scope": "continental",
        "confederation": "UEFA", "calendar": "europeu", "years": {"every": 1}, "create_week": 36, "prestige": 5,
        "participants": eu1_parts,
        "tiebreakers": ["points", "goal_diff", "goals_for", "wins"],
        "stages": [{"type": "swiss", "name": "Fase de liga", "rounds": 8, "dates": swiss_dates},
                   ko({"32": r(2, (59, 2), (60, 2)), "16": r(2, (62, 2), (64, 2)), "8": r(2, (66, 2), (67, 2)),
                       "4": r(2, (69, 2), (70, 2)), "2": r(1, (73, 5))}, "seeded", name="Mata-mata", neutral_final=True,
                      entrants=[{"prev_range": [1, 24]}])],
    })
    eu2_parts = []
    for cid, lid, a, b in [("ENG", "ENG_1", 7, 9), ("ESP", "ESP_1", 7, 9), ("ITA", "ITA_1", 6, 9), ("GER", "GER_1", 6, 9),
                           ("FRA", "FRA_1", 5, 8), ("POR", "POR_1", 5, 8), ("NED", "NED_1", 5, 7), ("BEL", "BEL_1", 3, 5)]:
        eu2_parts.append({"champion": CUP_NAMES[cid][0], "fallback_league": lid})
        eu2_parts.append({"league": lid, "from": a, "to": b})
    comps.append({
        "id": "CONT_EU2", "name": "Taça Europa de Clubes", "short": "TEC", "type": "continental", "scope": "continental",
        "confederation": "UEFA", "calendar": "europeu", "years": {"every": 1}, "create_week": 36, "prestige": 4,
        "exclude": ["CONT_EU1"], "participants": eu2_parts,
        "tiebreakers": ["points", "goal_diff", "goals_for", "wins"],
        "stages": [{"type": "swiss", "name": "Fase de liga", "rounds": 8, "dates": [[d[0], 3] for d in swiss_dates]},
                   ko({"32": r(2, (59, 3), (60, 3)), "16": r(2, (62, 3), (64, 3)), "8": r(2, (66, 3), (67, 3)),
                       "4": r(2, (69, 3), (70, 3)), "2": r(1, (72, 3))}, "seeded", name="Mata-mata", neutral_final=True,
                      entrants=[{"prev_range": [1, 24]}])],
    })
    comps.append({"id": "CONT_EU_SC", "name": "Supercopa Europeia", "short": "SCE", "type": "supercup", "scope": "continental",
                  "confederation": "UEFA", "calendar": "europeu", "years": {"every": 1}, "create_week": 32, "prestige": 3,
                  "participants": [{"champion": "CONT_EU1", "fallback_league": "ENG_1"}, {"champion": "CONT_EU2", "fallback_league": "ESP_1"}],
                  "stages": [ko({"2": r(1, (33, 2))}, "seeded", name="Final", neutral_final=True)]})
    comps.append({
        "id": "CONT_AS", "name": "Taça dos Campeões da Ásia", "short": "TCA", "type": "continental", "scope": "continental",
        "confederation": "AFC", "calendar": "europeu", "years": {"every": 1}, "create_week": 36, "prestige": 3,
        "participants": [{"league": "KSA_1", "from": 1, "to": 6}, {"league": "JPN_1", "from": 1, "to": 6}, {"league": "KOR_1", "from": 1, "to": 4}],
        "stages": [{"type": "groups", "name": "Fase de grupos", "groups": 4, "legs": 2, "advance": 2,
                    "dates": [[38, 2], [40, 2], [43, 2], [45, 2], [48, 2], [50, 2]]},
                   ko({"8": r(2, (62, 2), (64, 2)), "4": r(2, (66, 2), (67, 2)), "2": r(1, (70, 5))}, "group_cross", name="Mata-mata",
                      neutral_final=True)],
    })
    comps.append({
        "id": "CONT_AF", "name": "Taça dos Campeões da África", "short": "TCF", "type": "continental", "scope": "continental",
        "confederation": "CAF", "calendar": "europeu", "years": {"every": 1}, "create_week": 37, "prestige": 3,
        "participants": [{"league": "MAR_1", "from": 1, "to": 8}, {"league": "NGA_1", "from": 1, "to": 8}],
        "stages": [ko({"16": r(2, (39, 2), (42, 2)), "8": r(2, (47, 2), (49, 2)), "4": r(2, (57, 2), (61, 2)), "2": r(2, (67, 2), (70, 2))},
                      "draw", name="Mata-mata")],
    })
    comps.append({
        "id": "CWC", "name": "Mundial de Clubes", "short": "MDC", "type": "world_club", "scope": "world", "calendar": "anual",
        "years": {"every": 1}, "create_week": 48, "prestige": 5,
        "hosts": ["USA", "KSA", "MAR", "JPN", "BRA", "ESP", "MEX", "ENG", "ARG", "GER"], "host_base_year": 2026, "host_every": 1,
        "participants": [{"champion": "CONT_EU1"}, {"champion": "CONT_SA1"}, {"champion": "CONT_NA"}, {"champion": "CONT_AS"},
                         {"champion": "CONT_AF"}, {"champion": "CONT_SA2"}, {"champion": "CONT_EU2"}, {"host_league_champion": True}],
        "stages": [ko({"8": r(1, (50, 4)), "4": r(1, (51, 1)), "2": r(1, (51, 4))}, "seeded", name="Mata-mata", neutral_final=True,
                      neutral_all=True, seed_by="rating")],
    })
    # ---------------------------------------------------- seleções
    wc_hosts = ["USA", "ESP", "KSA", "BRA", "GER", "JPN", "MAR", "ARG", "ENG", "MEX"]
    for conf, fmt in [("UEFA", "groups"), ("CONMEBOL", "league"), ("CONCACAF", "league"), ("AFC", "league"), ("CAF", "league")]:
        st = ({"type": "groups", "name": "Grupos", "groups": 4, "legs": 2, "advance": 3, "best_extra": 1, "dates": QUAL_DATES}
              if fmt == "groups" else {"type": "league", "name": "Turno e returno", "legs": 2, "dates": QUAL_DATES})
        comps.append({
            "id": "WCQ_" + conf, "name": "Eliminatórias da Copa do Mundo (%s)" % conf, "short": "ELM", "type": "qualifier",
            "scope": "national_team", "confederation": conf, "calendar": "selecoes", "years": {"mod": 4, "rem": 0},
            "create_week": 10, "prestige": 3, "national": True,
            "participants": [{"confed_all": conf, "exclude_host_of": "WC", "host_year_offset": 2}],
            "tiebreakers": ["points", "goal_diff", "goals_for", "h2h"], "stages": [st],
        })
    comps.append({
        "id": "WCQ_PO", "name": "Repescagem Intercontinental", "short": "REP", "type": "qualifier", "scope": "national_team",
        "calendar": "selecoes", "years": {"mod": 4, "rem": 2}, "create_week": 9, "prestige": 3, "national": True,
        "participants": [{"qualifier": "WCQ_CONMEBOL", "pos": 5, "confed": "CONMEBOL"}, {"qualifier": "WCQ_AFC", "pos": 5, "confed": "AFC"},
                         {"qualifier": "WCQ_CONCACAF", "pos": 4, "confed": "CONCACAF"}, {"qualifier": "WCQ_CAF", "pos": 6, "confed": "CAF"}],
        "stages": [ko({"4": r(2, (11, 3), (11, 6))}, "bracket_order", name="Repescagem", max_rounds=1)],
    })
    comps.append({
        "id": "WC", "name": "Copa do Mundo", "short": "CDM", "type": "world_cup", "scope": "national_team", "calendar": "selecoes",
        "years": {"mod": 4, "rem": 2}, "create_week": 21, "prestige": 5, "national": True,
        "hosts": wc_hosts, "host_base_year": 2026, "host_every": 4, "teams_count": 32,
        "participants": [{"host": True}, {"qualifier": "WCQ_UEFA", "from": 1, "to": 13, "confed": "UEFA"},
                         {"qualifier": "WCQ_CONMEBOL", "from": 1, "to": 4, "confed": "CONMEBOL"},
                         {"qualifier": "WCQ_CONCACAF", "from": 1, "to": 3, "confed": "CONCACAF"},
                         {"qualifier": "WCQ_AFC", "from": 1, "to": 4, "confed": "AFC"},
                         {"qualifier": "WCQ_CAF", "from": 1, "to": 5, "confed": "CAF"},
                         {"winners_of": "WCQ_PO", "count": 2}],
        "tiebreakers": ["points", "goal_diff", "goals_for", "h2h"],
        "stages": [{"type": "groups", "name": "Fase de grupos", "groups": 8, "legs": 1, "advance": 2,
                    "dates": [[24, 4], [25, 1], [25, 5]]},
                   ko({"16": r(1, (26, 5)), "8": r(1, (27, 4)), "4": r(1, (28, 1)), "2": r(1, (28, 6))}, "group_cross",
                      name="Mata-mata", neutral_all=True, third_place=[28, 5])],
        "calendar_window": [24, 28],
    })
    comps.append({
        "id": "EURO", "name": "Eurocopa", "short": "EUR", "type": "nations_cup", "scope": "national_team", "confederation": "UEFA",
        "calendar": "selecoes", "years": {"mod": 4, "rem": 0}, "create_week": 22, "prestige": 4, "national": True,
        "participants": [{"confed_top": "UEFA", "count": 16}],
        "tiebreakers": ["points", "h2h", "goal_diff", "goals_for"],
        "stages": [{"type": "groups", "name": "Fase de grupos", "groups": 4, "legs": 1, "advance": 2, "dates": [[24, 4], [25, 1], [25, 5]]},
                   ko({"8": r(1, (26, 5)), "4": r(1, (27, 2)), "2": r(1, (27, 6))}, "group_cross", name="Mata-mata", neutral_all=True)],
    })
    comps.append({
        "id": "COPA_AM", "name": "Copa América", "short": "CAM", "type": "nations_cup", "scope": "national_team",
        "confederation": "CONMEBOL", "calendar": "selecoes", "years": {"mod": 4, "rem": 0}, "create_week": 22, "prestige": 4,
        "national": True,
        "participants": [{"confed_all": "CONMEBOL"}, {"confed_top": "CONCACAF", "count": 6}],
        "tiebreakers": ["points", "goal_diff", "goals_for", "h2h"],
        "stages": [{"type": "groups", "name": "Fase de grupos", "groups": 4, "legs": 1, "advance": 2, "dates": [[24, 3], [25, 0], [25, 4]]},
                   ko({"8": r(1, (26, 4)), "4": r(1, (27, 1)), "2": r(1, (27, 5))}, "group_cross", name="Mata-mata", neutral_all=True)],
    })
    return comps


# ----------------------------------------------------------------------------------------------- características
TRAITS = [
 ("equilibrado", "Equilibrado", "Sem pontos fracos: pequenos bônus em quase tudo.", {"balance_contact": 1.03, "pass_accuracy": 1.02,
   "shot_accuracy": 1.02, "dribble_control": 1.02, "tackle_success": 1.02}, [], True, {"overall": 72}),
 ("agil", "Ágil", "Gira rápido e muda de direção sem perder a bola.", {"agility_turn": 1.12, "dribble_control": 1.04}, [], True,
  {"attributes": {"agilidade": 82}}),
 ("veloz", "Veloz", "Arrancada e velocidade máxima acima da média.", {"sprint_speed": 1.06, "acceleration": 1.08}, [], True,
  {"attributes": {"velocidade": 84, "aceleracao": 82}}),
 ("forte", "Forte", "Ganha as divididas e protege a bola no corpo.", {"balance_contact": 1.15, "shoulder_charge": 1.15, "header_power": 1.05},
  [], True, {"attributes": {"forca": 82}}),
 ("resistente", "Resistente", "Cansa menos e se machuca menos.", {"stamina_drain": 0.88, "injury_risk": 0.85}, [], True,
  {"attributes": {"folego": 82}}),
 ("finalizador", "Finalizador", "Chutes mais precisos dentro e fora da área.", {"shot_accuracy": 1.10, "shot_power": 1.03},
  ["CA", "SA", "PD", "PE", "MEI"], True, {"attributes": {"finalizacao": 82}}),
 ("artilheiro_area", "Artilheiro de Área", "Mortal dentro da área: finaliza de primeira e cabeceia bem.",
  {"box_finishing": 1.15, "header_accuracy": 1.05, "rebound_reaction": 1.05}, ["CA", "SA"], False,
  {"attributes": {"finalizacao": 80, "posicionamento": 80}, "stats": {"goals": 30}}),
 ("chute_longe", "Chute de Longe", "Bomba de fora da área com boa precisão.", {"long_shot_accuracy": 1.15, "shot_power": 1.06}, [], True,
  {"attributes": {"chute_longe": 80, "forca_chute": 78}}),
 ("armador", "Armador", "Passes curtos e enfiadas mais precisos.", {"pass_accuracy": 1.08, "through_pass_accuracy": 1.10},
  ["VOL", "MC", "MEI", "MD", "ME"], True, {"attributes": {"passe_curto": 80, "visao": 78}}),
 ("maestro", "Maestro", "Dita o ritmo do jogo: lançamentos e enfiadas de outro nível.",
  {"pass_accuracy": 1.10, "through_pass_accuracy": 1.15, "long_pass_accuracy": 1.12, "team_morale": 1.03}, ["VOL", "MC", "MEI"], False,
  {"attributes": {"visao": 86, "passe_curto": 85}, "overall": 82, "stats": {"assists": 40}}),
 ("driblador", "Driblador", "Conduz a bola colada ao pé em velocidade.", {"dribble_speed": 1.08, "dribble_control": 1.10,
   "skill_move_success": 1.08}, [], True, {"attributes": {"drible": 82}}),
 ("habilidoso", "Habilidoso", "Dribles de efeito saem com muito mais facilidade.", {"skill_move_success": 1.18, "first_touch": 1.08},
  [], False, {"attributes": {"drible": 85, "agilidade": 82}, "skill_moves": 4}),
 ("cabeceador", "Cabeceador", "Sobe mais alto e cabeceia com força e direção.", {"header_accuracy": 1.12, "header_power": 1.12,
   "jump_height": 1.05}, [], True, {"attributes": {"cabeceio": 80, "impulsao": 75}}),
 ("cobrador_falta", "Cobrador de Falta", "Mais efeito e precisão nas bolas paradas.", {"free_kick_curve": 1.18, "free_kick_accuracy": 1.15},
  [], True, {"attributes": {"cobranca_falta": 80, "curva": 78}}),
 ("especialista_penaltis", "Especialista em Pênaltis", "Frieza e precisão na marca da cal.", {"penalty_composure": 1.2,
   "penalty_accuracy": 1.12}, [], True, {"attributes": {"penalti": 82, "compostura": 75}}),
 ("muralha", "Muralha", "Desarma e intercepta com segurança; difícil de passar.", {"tackle_success": 1.10, "balance_contact": 1.08,
   "interception_range": 1.08}, ["ZAG", "VOL", "LD", "LE", "ALD", "ALE"], True, {"attributes": {"marcacao": 82, "desarme": 82}}),
 ("carrinho_preciso", "Carrinho Preciso", "Carrinhos que pegam a bola, não o adversário.", {"slide_tackle_success": 1.18, "foul_risk": 0.85},
  ["ZAG", "VOL", "LD", "LE", "ALD", "ALE", "MC"], False, {"attributes": {"carrinho": 82, "desarme": 78}}),
 ("lider", "Líder", "Inspira os companheiros: o time joga mais confiante.", {"team_morale": 1.06, "pressure_resistance": 1.05}, [], False,
  {"attributes": {"compostura": 75}, "overall": 75, "age": 26, "stats": {"apps": 150}}),
 ("frio", "Frio", "Não treme em momentos decisivos.", {"penalty_composure": 1.10, "shot_accuracy": 1.04, "pressure_resistance": 1.15},
  [], True, {"attributes": {"compostura": 84}}),
 ("paredao", "Paredão", "Goleiro seguro: alcança bolas difíceis.", {"gk_reflex": 1.10, "gk_reach": 1.06, "gk_handling": 1.05}, ["GOL"], True,
  {"attributes": {"gol_reflexo": 82, "gol_posicionamento": 80}}),
 ("goleiro_libero", "Goleiro Líbero", "Sai do gol para cortar lançamentos e joga com os pés.", {"gk_rush": 1.20, "pass_accuracy": 1.06,
   "sprint_speed": 1.04}, ["GOL"], True, {"attributes": {"gol_reposicao": 78, "passe_curto": 55}}),
 ("reflexo_felino", "Reflexo Felino", "Defesas à queima-roupa que parecem impossíveis.", {"gk_reflex": 1.18, "gk_dive_speed": 1.10},
  ["GOL"], False, {"attributes": {"gol_reflexo": 86, "gol_mergulho": 84}}),
 ("pegador_penaltis", "Pegador de Pênaltis", "Lê o batedor e pula no canto certo com mais frequência.", {"gk_penalty_save": 1.25},
  ["GOL"], False, {"attributes": {"gol_mergulho": 80, "gol_posicionamento": 80}, "stats": {"clean_sheets": 20}}),
 ("garcom", "Garçom", "Serve os atacantes: cruzamentos e assistências na medida.", {"through_pass_accuracy": 1.10, "cross_accuracy": 1.10,
   "pass_accuracy": 1.05}, [], False, {"attributes": {"passe_curto": 80, "visao": 80}, "stats": {"assists": 25}}),
 ("incansavel", "Incansável", "Corre os 90 minutos e se recupera rápido entre os piques.", {"stamina_drain": 0.80, "sprint_recovery": 1.15},
  [], False, {"attributes": {"folego": 88}}),
 ("polivalente", "Polivalente", "Rende bem fora da posição de origem.", {"position_penalty": 0.5}, [], True,
  {"overall": 70, "alt_positions": 2}),
 ("cruzador", "Cruzador", "Cruzamentos venenosos da linha de fundo.", {"cross_accuracy": 1.15},
  ["LD", "LE", "ALD", "ALE", "MD", "ME", "PD", "PE"], True, {"attributes": {"cruzamento": 82}}),
 ("lancador", "Lançador", "Lançamentos longos precisos que viram o jogo.", {"long_pass_accuracy": 1.15}, [], False,
  {"attributes": {"passe_longo": 84}}),
 ("racudo", "Raçudo", "Briga por todas as bolas e contagia o time.", {"tackle_success": 1.05, "stamina_drain": 0.95, "foul_risk": 1.10,
   "team_morale": 1.02}, [], True, {"attributes": {"agressividade": 80, "folego": 75}}),
 ("oportunista", "Oportunista", "Sempre no lugar certo para o rebote.", {"rebound_reaction": 1.15, "box_finishing": 1.06},
  ["CA", "SA", "PD", "PE", "MEI"], False, {"attributes": {"reacao": 84, "posicionamento": 80}}),
 ("experiente", "Experiente", "Joga com a cabeça: comete menos faltas e não se afoba.", {"pressure_resistance": 1.10, "foul_risk": 0.90},
  [], False, {"age": 31, "stats": {"apps": 300}}),
 ("joia_da_base", "Joia da Base", "Aprende rápido: ganha mais experiência nos treinos.", {"xp_gain": 1.15}, [], True,
  {"max_age": 19, "potential": 85}),
 ("profissional", "Profissional Exemplar", "Cuida do corpo e treina sério: evolui mais e se machuca menos.",
  {"xp_gain": 1.08, "injury_risk": 0.90}, [], False, {"stats": {"trainings": 100}}),
]


def build_traits():
    out = []
    for tid, name, desc, mods, pos, starter, req in TRAITS:
        out.append({"id": tid, "name": name, "description": desc, "modifiers": mods, "positions": pos,
                    "starter": starter, "unlockable": True, "requirements": req})
    return out


# ----------------------------------------------------------------------------------------------- pools
def build_pools():
    out = {}
    for pid, p in POOLS.items():
        first = [x for x in dict.fromkeys(p["first"]) if x not in BANNED]
        last = [x for x in dict.fromkeys(p["last"]) if x not in BANNED]
        d = {"id": pid, "first": first, "last": last, "display": p.get("display", "last"),
             "nickname_chance": p.get("nickname_chance", 0.0), "double_last_chance": p.get("double_last_chance", 0.0),
             "skin_tone_weights": p["skin"], "hair_texture_weights": p["texture"], "hair_color_weights": p["hair"],
             "eye_color_weights": p["eyes"], "height_bias_cm": p.get("height", 0)}
        if "nicknames" in p:
            d["nicknames"] = [x for x in dict.fromkeys(p["nicknames"]) if x not in BANNED]
        out[pid] = d
    return out


def build_countries(pools):
    out = []
    for cid, name, adj, conf, cont, flag, rating, pools_w, extra in COUNTRIES:
        for pid, _ in pools_w:
            assert pid in pools, (cid, pid)
        c = {"id": cid, "name": name, "adjective": adj, "confederation": conf, "continent": cont, "flag_colors": flag,
             "name_pool": pools_w[0][0], "name_pools": [{"pool": p, "weight": w} for p, w in pools_w],
             "national_team_rating": rating, "has_league": False}
        if "skin" in extra:
            c["skin_tone_weights"] = extra["skin"]
        if "texture" in extra:
            c["hair_texture_weights"] = extra["texture"]
        if "hair" in extra:
            c["hair_color_weights"] = extra["hair"]
        out.append(c)
    return out


def dump(path, data, compact=False):
    with open(path, "w", encoding="utf-8") as f:
        if compact:
            json.dump(data, f, ensure_ascii=False, separators=(",", ":"))
        else:
            json.dump(data, f, ensure_ascii=False, indent=1)
        f.write("\n")


def main():
    pools = build_pools()
    countries = build_countries(pools)
    teams, leagues = build_teams_and_leagues()
    league_countries = {l["country_id"] for l in leagues}
    for c in countries:
        c["has_league"] = c["id"] in league_countries
    comps = build_competitions(teams, leagues)
    traits = build_traits()
    # validações básicas
    ids = [t["id"] for t in teams]
    assert len(ids) == len(set(ids)), "ids de times repetidos"
    for l in leagues:
        assert len(l["teams"]) == len(set(l["teams"]))
    os.makedirs(os.path.join(DATA, "names"), exist_ok=True)
    dump(os.path.join(DATA, "countries.json"), countries)
    dump(os.path.join(DATA, "leagues.json"), leagues)
    dump(os.path.join(DATA, "teams.json"), teams)
    dump(os.path.join(DATA, "competitions.json"), comps)
    dump(os.path.join(DATA, "traits.json"), traits)
    for pid, p in pools.items():
        assert len(p["first"]) >= 30 and len(p["last"]) >= 30, (pid, len(p["first"]), len(p["last"]))
        dump(os.path.join(DATA, "names", pid + ".json"), p, compact=True)
    print("nomes: " + ", ".join("%s %d/%d" % (k, len(v["first"]), len(v["last"])) for k, v in pools.items()))
    print("países=%d ligas=%d times=%d competições=%d traits=%d pools=%d" % (
        len(countries), len(leagues), len(teams), len(comps), len(traits), len(pools)))
    for l in leagues:
        print("  %-6s %2d times  %s" % (l["id"], len(l["teams"]), l["name"]))


if __name__ == "__main__":
    main()
