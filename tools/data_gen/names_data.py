# -*- coding: utf-8 -*-
"""Pools de nomes por cultura (fonte de data/names/*.json).
Cada pool: first, last (listas), nicknames (opcional), estilo de exibição e pesos de aparência.
'_' vira espaço (sobrenomes compostos). Edite aqui e rode tools/data_gen/gen_world_data.py.
"""

def W(s):
    return [x.replace("_", " ") for x in s.split()]

# Tons de pele 0 (muito clara) .. 9 (muito escura). Texturas: liso, ondulado, cacheado, crespo.
POOLS = {
 "pt_br": dict(
  first=W("""Gabriel Lucas Matheus Pedro Guilherme Rafael Gustavo Felipe João_Pedro Bruno Thiago Vinícius Rodrigo
  Leonardo Diego Daniel Eduardo André Caio Igor Ramon Renan Douglas Wesley Wellington Willian Everton Éverson Anderson
  Alisson Ederson Weverton Hugo Arthur Davi Miguel Heitor Bernardo Enzo Samuel Murilo Luan Kaique Kauã Ryan Yuri Luiz_Henrique
  Marcos Marcelo Fabrício Fábio Fernando Roberto Ronaldo Ricardo Rômulo Robson Reinaldo Paulo Paulinho Sérgio Alex Alexandre
  Cléber Claudinei Jefferson Jonathan Jorge Júlio Leandro Lúcio Maicon Márcio Mauricio Nathan Otávio Patrick Raul Ruan
  Sávio Talles Vitor Victor Wanderson Weslley Yago Allan Antônio Carlos Cássio Danilo Dudu Emerson Erick Estêvão Fabinho
  Gerson Giovanni Henrique Ítalo Jean Joel Kenedy Lázaro Lincoln Marlon Nicolas Raphael Richarlison Thalles Vanderson"""),
  last=W("""Silva Santos Oliveira Souza Pereira Lima Carvalho Ferreira Rodrigues Almeida Costa Gomes Martins Araújo Ribeiro
  Barbosa Rocha Dias Nascimento Moreira Cardoso Teixeira Correia Mendes Nunes Soares Vieira Monteiro Moura Cavalcanti
  Freitas Batista Pinto Campos Ramos Andrade Castro Machado Lopes Fernandes Azevedo Melo Pires Fonseca Duarte Brito
  Sampaio Tavares Bezerra Farias Coelho Siqueira Rezende Guimarães Queiroz Xavier Assis Bastos Borges Cunha Leal Macedo
  Marques Miranda Neves Paiva Prado Reis Sales Toledo Viana Aguiar Amaral Arruda Brandão Caldeira Damasceno Esteves Falcão
  Godoy Jesus Lacerda Magalhães Matos Medeiros Morais Nogueira Pacheco Peixoto Pimentel Porto Quintela Rangel Sardinha
  Seixas Valente Vasconcelos Veloso Bittencourt Conceição dos_Santos da_Silva de_Souza"""),
  nicknames=W("""Juninho Dudu Pedrinho Zezinho Tiquinho Neném Gabigol Bruninho Marquinhos Luizão Paulinho Fabinho Didi Pepê
  Tchê Bebeto Kaká Juca Dedé Gaúcho Baiano Mineiro Paraíba Cearense Alemão Nego Tetê Guga Lelê Biro Rony Pato Jô Vavá
  Toninho Carlinhos Ronaldinho Robinho Wendel Raphinha Andrezinho Zé_Rafael Zé_Roberto Jorginho Thiaguinho Felipinho
  Gilberto Matheuzinho Kaio_Jorge Luisinho Hulk Deco Cafu Chicão Fred Léo Lula Tuta Nino Gil Pita"""),
  display="brasileiro", nickname_chance=0.22, double_last_chance=0.25,
  skin=[6, 9, 11, 12, 12, 12, 11, 10, 9, 8],
  texture={"liso": 30, "ondulado": 25, "cacheado": 25, "crespo": 20},
  hair={"preto": 45, "castanho_escuro": 30, "castanho": 14, "castanho_claro": 6, "loiro": 4, "ruivo": 1},
  eyes={"castanho_escuro": 50, "castanho": 30, "mel": 10, "verde": 6, "azul": 4}, height=0),
 "pt_pt": dict(
  first=W("""João Diogo Rúben Gonçalo Bernardo Rafael Tiago Pedro Francisco Nuno Bruno Ricardo André Rui Vítor Miguel
  Hugo Filipe Fábio Daniel Martim Tomás Duarte Henrique Luís José António Manuel Sérgio Carlos Renato Vitinha Otávio
  Gil Dinis Leonel Simão Paulo Hélder Jorge Samuel Gustavo Afonso Rodrigo Guilherme Leandro Ivo Telmo Xavier Raphael"""),
  last=W("""Silva Santos Ferreira Pereira Oliveira Costa Rodrigues Martins Jesus Sousa Fernandes Gonçalves Gomes Lopes
  Marques Alves Almeida Ribeiro Pinto Carvalho Teixeira Moreira Correia Mendes Nunes Soares Vieira Monteiro Cardoso Rocha
  Raposo Neves Coelho Cruz Cunha Pires Ramos Reis Simões Antunes Matos Fonseca Morais Lourenço Batista Freitas Moura
  Leite Guerreiro Patrício Palhinha Dalot Inácio Quaresma Nani Carvalhal Brito Peixoto Barros Esteves Faria Amorim"""),
  display="last", double_last_chance=0.3,
  skin=[18, 22, 20, 14, 8, 5, 4, 4, 3, 2],
  texture={"liso": 45, "ondulado": 35, "cacheado": 13, "crespo": 7},
  hair={"preto": 40, "castanho_escuro": 35, "castanho": 15, "castanho_claro": 6, "loiro": 4},
  eyes={"castanho_escuro": 45, "castanho": 30, "mel": 10, "verde": 9, "azul": 6}, height=-1),
 "es_es": dict(
  first=W("""Álvaro Pablo Sergio Javier Daniel Alejandro David Carlos Adrián Iker Marcos Jorge Raúl Diego Mario Rubén
  Íñigo Unai Aitor Ander Mikel Gorka Asier Jon Oier Xabi Jordi Pau Marc Gerard Ferran Dani Isco Koke Saúl Rodrigo Héctor
  Nacho Dani_Olmo Gavi Pedri Fermín Óscar Lucas Hugo Martín Nico Alex Borja Samu Fran Rafa Santi Joselu Juanmi Antonio
  Manuel Iván Víctor Aleix Bryan Yeremy Mikel_Oyarzabal Robert Joan Ansu Lamine Eric Aymeric Jesús Miguel"""),
  last=W("""García Fernández González Rodríguez López Martínez Sánchez Pérez Gómez Martín Jiménez Ruiz Hernández Díaz
  Moreno Muñoz Álvarez Romero Alonso Gutiérrez Navarro Torres Domínguez Vázquez Ramos Gil Ramírez Serrano Blanco Molina
  Morales Suárez Ortega Delgado Castro Ortiz Rubio Marín Sanz Iglesias Medina Garrido Cortés Castillo Santos Lozano
  Guerrero Cano Prieto Méndez Cruz Calvo Gallego Vidal León Herrera Márquez Peña Flores Cabrera Campos Vega Fuentes
  Carrasco Diez Reyes Caballero Nieto Aguilar Pascual Herrero Montero Hidalgo Giménez Ibáñez Ferrer Durán Santiago Benítez
  Mora Vicente Arias Vargas Carmona Crespo Román Pastor Soto Sáez Velasco Moya Soler Parra Esteban Bravo Gallardo Rojas
  Etxeberria Zubimendi Aguirre Olabarria Arrizabalaga Llorente Busquets Puyol Xavier Iniesta Pedraza Merino Oyarzabal"""),
  display="last", double_last_chance=0.15,
  skin=[16, 24, 22, 14, 8, 5, 4, 3, 2, 2],
  texture={"liso": 45, "ondulado": 33, "cacheado": 14, "crespo": 8},
  hair={"preto": 35, "castanho_escuro": 38, "castanho": 16, "castanho_claro": 6, "loiro": 4, "ruivo": 1},
  eyes={"castanho_escuro": 45, "castanho": 30, "mel": 10, "verde": 9, "azul": 6}, height=-1),
 "es_rio": dict(
  first=W("""Lautaro Julián Enzo Alexis Rodrigo Nicolás Lionel Ángel Emiliano Cristian Nahuel Leandro Gonzalo Paulo
  Lisandro Germán Marcos Exequiel Valentín Thiago Franco Facundo Matías Agustín Joaquín Santiago Tomás Ignacio Federico
  Guido Gastón Leonardo Maximiliano Juan_Martín Lucas Ezequiel Mauro Darío Ramiro Bruno Brian Claudio Walter Sergio
  Hernán Diego Fernando Luis Martín Gabriel Giuliano Alan Kevin Elías Fabricio Damián Agustín Mateo Benjamín Federico
  Edinson Luis_Alberto Darwin Ronald Manuel Rodrigo Maximiliano Giorgian Facundo Nicolás Sebastián Jonathan"""),
  last=W("""Martínez Fernández Rodríguez González Gómez López Díaz Pérez Sánchez Romero Álvarez Acosta Benítez Medina
  Suárez Herrera Aguirre Giménez Ruiz Torres Ríos Molina Castro Sosa Ortiz Rojas Silva Núñez Luna Juárez Cabrera Ramos
  Morales Ferreyra Godoy Domínguez Vera Peralta Ledesma Moreno Paredes Barrios Correa Toledo Quiroga Ojeda Figueroa
  Di_María Paredes De_Paul Otamendi Mac_Allister Lo_Celso Dybala Higuaín Agüero Tagliafico Lautaro Montiel Molina Pezzella
  Rossi Russo Bianchi Ferrari Romano Colombo Ricci Marino Greco Bruno Gallo Conti Mancini Costa Rinaldi Lombardi Moretti
  Barbieri Fontana Santoro Mariani Rizzo Caruso Ferraro Galli Palacios Cavani Valverde Bentancur Araujo Giménez Olivera
  Rodríguez Varela Viña Ugarte Nández Pellistri Arrascaeta Muslera Godín Forlán Recoba Lugano Coates Cáceres Pereiro"""),
  display="last", double_last_chance=0.05,
  skin=[18, 24, 22, 15, 9, 5, 3, 2, 1, 1],
  texture={"liso": 48, "ondulado": 32, "cacheado": 14, "crespo": 6},
  hair={"preto": 32, "castanho_escuro": 38, "castanho": 17, "castanho_claro": 7, "loiro": 5, "ruivo": 1},
  eyes={"castanho_escuro": 40, "castanho": 30, "mel": 12, "verde": 10, "azul": 8}, height=0),
 "es_latam": dict(
  first=W("""José Juan Luis Carlos Jorge Miguel Jesús Alejandro Fernando Andrés Héctor Raúl Diego Javier Edson Hirving
  Guillermo Raúl Orbelín Uriel Santiago César Alexis Erick Jesús_Manuel Kevin Brayan Jhon Yerry Davinson Duván Radamel
  James Juan_Guillermo Luis_Fernando Jhon_Jáder Wilmar Yaser Mateus Richard Arturo Alexis Charles Gary Mauricio Claudio
  Eduardo Ben Marcelino Moisés Piero Renato Gianluca André Christian Enner Ángel Pervis Kendry Moisés Félix Gonzalo
  Miguel_Ángel Antonio Julio Alfredo Óscar Keylor Bryan Joel Aníbal Ismael Roberto Romell Alberth Tomás Salomón Josef"""),
  last=W("""Hernández García Martínez López González Rodríguez Pérez Sánchez Ramírez Flores Gómez Díaz Torres Vázquez
  Cruz Morales Reyes Jiménez Ruiz Mendoza Castillo Ortiz Moreno Romero Herrera Medina Aguilar Vargas Castro Ramos Chávez
  Guerrero Rojas Salazar Rivera Cárdenas Valencia Mosquera Cuadrado Zapata Murillo Arias Cuesta Lerma Borja Muñoz Quintero
  Córdoba Montero Palacios Caicedo Estupiñán Hincapié Plata Valencia Preciado Arboleda Sarmiento Ibarra Vidal Sánchez
  Bravo Medel Isla Aránguiz Vargas Valdivia Pinares Brereton Suazo Mena Guerrero Advíncula Lapadula Tapia Cueva Gallese
  Almirón Gómez Alderete Enciso Sanabria Rondón Soteldo Machís Herrera Navas Campbell Waston Ochoa Raúl Lozano Alvarado
  Gutiérrez Huerta Vega Ochoa Orozco Montes Antuna Pineda Lainez Corona Moreno Salcedo Araujo Edson Álvarez Giménez"""),
  display="last", double_last_chance=0.12,
  skin=[4, 8, 14, 18, 18, 14, 10, 7, 4, 3],
  texture={"liso": 50, "ondulado": 25, "cacheado": 15, "crespo": 10},
  hair={"preto": 60, "castanho_escuro": 28, "castanho": 9, "castanho_claro": 2, "loiro": 1},
  eyes={"castanho_escuro": 65, "castanho": 25, "mel": 6, "verde": 3, "azul": 1}, height=-2),
 "en": dict(
  first=W("""Harry Jack Oliver James George Charlie Thomas William Joshua Jacob Daniel Samuel Joseph Benjamin Alexander
  Ryan Luke Mason Declan Jordan Kyle Marcus Jude Phil Bukayo Cole Trent Reece Conor Callum Jarrod Ollie Eberechi Ezri
  Morgan Ross Tyler Kieran Aaron Lewis Liam Connor Ben Dominic Jamie Danny Kalvin Levi Curtis Harvey Ethan Noah Leo Max
  Archie Freddie Alfie Rhys Owen Andrew Scott Callum Billy Lloyd Aiden Ashley Wes Chris Michael Christian Tim Weston
  Brenden Gio Tyler Matt Josh Sergiño Antonee Ricardo DeAndre Zack Walker Miles Caden"""),
  last=W("""Smith Jones Williams Taylor Brown Davies Evans Wilson Thomas Johnson Roberts Robinson Thompson Wright Walker
  White Edwards Hughes Green Hall Lewis Harris Clarke Patel Jackson Wood Turner Martin Cooper Hill Ward Morris Moore Clark
  Lee King Baker Harrison Morgan Allen James Scott Phillips Watson Davis Parker Price Bennett Young Griffiths Mitchell
  Kelly Cook Carter Richardson Bailey Collins Bell Shaw Murphy Miller Cox Richards Khan Marshall Anderson Simpson Ellis
  Adams Singh Begum Wilkinson Foster Chapman Powell Webb Rogers Gray Mason Ali Hunt Hussain Campbell Matthews Owen Palmer
  Holmes Mills Barnes Knight Lloyd Butler Russell Barker Fisher Stevens Jenkins Murray Dixon Harvey Graham Pearson
  Ahmed Fletcher Walsh Kaur Gibson Howard Andrews Stewart Elliott Reynolds Saunders Payne Fox Ford Pearce Day Brooks
  West Lawrence Cole Atkinson Bradley Spencer Gill Dawson Ball Burton O'Brien Watts Rose Booth Perry Ryan Grant Wells
  Armstrong Francis Rees Hayes Hart Hudson Newman Barrett Pope Sterling Rashford Saka Rice Kane Bellingham Trippier"""),
  display="last", double_last_chance=0.0,
  skin=[30, 24, 12, 6, 4, 4, 5, 6, 5, 4],
  texture={"liso": 50, "ondulado": 25, "cacheado": 12, "crespo": 13},
  hair={"castanho_escuro": 25, "castanho": 27, "castanho_claro": 16, "loiro": 14, "loiro_claro": 5, "preto": 9, "ruivo": 4},
  eyes={"azul": 30, "castanho": 28, "verde": 14, "castanho_escuro": 18, "cinza": 6, "mel": 4}, height=1),
 "it": dict(
  first=W("""Alessandro Andrea Francesco Lorenzo Matteo Federico Gianluigi Leonardo Giovanni Marco Davide Nicolò Riccardo
  Simone Stefano Mattia Gabriele Giacomo Manuel Daniele Fabio Ciro Domenico Giorgio Luca Paolo Roberto Antonio Salvatore
  Raffaele Vincenzo Emanuele Pietro Tommaso Samuele Filippo Michele Moise Sandro Bryan Destiny Wilfried Guglielmo Rafael
  Alessio Cristian Dario Diego Edoardo Elia Enrico Ettore Fausto Gianluca Ivan Jacopo Kevin Luigi Mirko Nicola Pasquale
  Sergio Valerio"""),
  last=W("""Rossi Russo Ferrari Esposito Bianchi Romano Colombo Ricci Marino Greco Bruno Gallo Conti De_Luca Mancini Costa
  Giordano Rizzo Lombardi Moretti Barbieri Fontana Santoro Mariani Rinaldi Caruso Ferrara Galli Martini Leone Longo
  Gentile Martinelli Vitale Lombardo Serra Coppola De_Santis D'Angelo Marchetti Parisi Villa Conte Ferraro Ferri Fabbri
  Bianco Marini Grasso Valentini Messina Sala De_Angelis Gatti Pellegrini Palumbo Sanna Farina Rizzi Monti Cattaneo
  Morelli Amato Silvestri Mazza Testa Grassi Pellegrino Carbone Giuliani Benedetti Barone Rossetti Caputo Montanari
  Guerra Palmieri Bernardi Martino Fiore De_Rosa Ferretti Bellini Basile Riva Donati Piras Vitali Battaglia Sartori
  Neri Costantini Milani Pagano Ruggiero Sorrentino D'Amico Orlando Damico Negri Bastoni Barella Chiesa Donnarumma
  Locatelli Scamacca Raspadori Dimarco Frattesi Calafiori Retegui Tonali Pellegrini Zaniolo Spinazzola Bonucci Chiellini"""),
  display="last", double_last_chance=0.0,
  skin=[14, 22, 24, 16, 9, 5, 3, 3, 2, 2],
  texture={"liso": 42, "ondulado": 36, "cacheado": 15, "crespo": 7},
  hair={"preto": 30, "castanho_escuro": 40, "castanho": 18, "castanho_claro": 7, "loiro": 5},
  eyes={"castanho_escuro": 40, "castanho": 32, "mel": 10, "verde": 10, "azul": 8}, height=0),
 "de": dict(
  first=W("""Thomas Manuel Joshua Leon Kai Florian Jamal Leroy Serge Niklas Antonio Jonathan Robin Lukas Maximilian Felix
  Julian Timo Marc-André Ilkay Mats Toni Benjamin David Nico Tim Jan Kevin Christoph Sebastian Tobias Matthias Stefan
  Philipp Jonas Paul Moritz Luca Finn Ben Elias Noah Tom Marvin Pascal Dennis Marco Mario Lars Sven Nils Malick Karim
  Youssoufa Armel Aleksandar Deniz Kerem Emre Mergim Granit Xherdan Breel Manuel_Akanji Yann Fabian Silvan Ricardo
  Marcel Konrad Christian Michael Andreas Dominik Patrick Rafael Waldemar Angelo Chris Lennart"""),
  last=W("""Müller Schmidt Schneider Fischer Weber Meyer Wagner Becker Schulz Hoffmann Schäfer Koch Bauer Richter Klein
  Wolf Schröder Neumann Schwarz Zimmermann Braun Krüger Hofmann Hartmann Lange Schmitt Werner Schmitz Krause Meier Lehmann
  Schmid Schulze Maier Köhler Herrmann König Walter Mayer Huber Kaiser Fuchs Peters Lang Scholz Möller Weiß Jung Hahn
  Schubert Vogel Friedrich Keller Günther Frank Berger Winkler Roth Beck Lorenz Baumann Franke Albrecht Schuster Simon
  Ludwig Böhm Winter Kraus Martin Schumacher Krämer Vogt Stein Jäger Otto Sommer Groß Seidel Heinrich Brandt Haas
  Schreiber Graf Schulte Dietrich Ziegler Kuhn Kühn Pohl Engel Horn Busch Bergmann Thomas Voigt Sauer Arnold Wolff Pfeiffer
  Kimmich Goretzka Musiala Wirtz Havertz Rüdiger Sané Gnabry Tah Raum Mittelstädt Undav Füllkrug Andrich Schlotterbeck"""),
  display="last", double_last_chance=0.0,
  skin=[30, 28, 14, 8, 5, 3, 3, 4, 3, 2],
  texture={"liso": 55, "ondulado": 25, "cacheado": 10, "crespo": 10},
  hair={"castanho": 28, "castanho_escuro": 22, "castanho_claro": 18, "loiro": 18, "loiro_claro": 5, "preto": 8, "ruivo": 1},
  eyes={"azul": 34, "castanho": 26, "verde": 14, "castanho_escuro": 14, "cinza": 10, "mel": 2}, height=2),
 "fr": dict(
  first=W("""Kylian Antoine Olivier Hugo Raphaël Lucas Théo Jules Benjamin Adrien Aurélien Eduardo Ousmane Kingsley Randal
  Marcus Mike William Dayot Ibrahima Warren Bradley Rayan Michael Désiré Manu Maxence Mathys Enzo Nathan Clément Thomas
  Alexandre Julien Romain Florian Kévin Yann Benoît Jordan Anthony Maxime Paul Pierre Louis Arthur Gabriel Léo Mathis
  Malo Nolan Tanguy Wesley Moussa Youssouf Khéphren Jean-Clair Matteo Corentin Loïc Steve Lilian Thierry Zinedine Franck
  Bafétimbi Lassana Mamadou Boubacar Ibrahim Mattéo Valentin Quentin Baptiste Bastien Rémy Sébastien Vincent Jérémy"""),
  last=W("""Martin Bernard Dubois Thomas Robert Richard Petit Durand Leroy Moreau Simon Laurent Lefebvre Michel Garcia
  David Bertrand Roux Vincent Fournier Morel Girard André Lefèvre Mercier Dupont Lambert Bonnet François Martinez Legrand
  Garnier Faure Rousseau Blanc Guérin Muller Henry Roussel Nicolas Perrin Morin Mathieu Clément Gauthier Dumont Lopez
  Fontaine Chevalier Robin Masson Sanchez Gérard Nguyen Boyer Denis Lemaire Duval Joly Gautier Roger Roche Roy Noël Meyer
  Lucas Meunier Jean Pérez Marchand Dufour Blanchard Marie Barbier Brun Dumas Brunet Schmitt Leroux Colin Fernandez
  Pierre Renard Arnaud Rolland Caron Aubert Giraud Leclerc Vidal Bourgeois Renaud Lemoine Picard Gaillard Philippe
  Lacroix Dupuis Olivier Rey Mbappé Griezmann Giroud Lloris Pavard Varane Hernandez Rabiot Tchouaméni Camavinga Koundé
  Saliba Upamecano Kolo_Muani Thuram Coman Dembélé Maignan Konaté Zaïre-Emery Cherki Barcola Olise Doué Guendouzi"""),
  display="last", double_last_chance=0.0,
  skin=[24, 22, 14, 8, 5, 4, 6, 7, 6, 4],
  texture={"liso": 48, "ondulado": 24, "cacheado": 13, "crespo": 15},
  hair={"castanho_escuro": 30, "castanho": 25, "preto": 18, "castanho_claro": 14, "loiro": 10, "ruivo": 3},
  eyes={"castanho": 32, "azul": 22, "castanho_escuro": 22, "verde": 14, "mel": 6, "cinza": 4}, height=1),
 "nl": dict(
  first=W("""Virgil Frenkie Matthijs Memphis Cody Denzel Nathan Stefan Daley Tijjani Xavi Jurriën Jeremie Micky Wout
  Teun Joey Brian Ryan Kenneth Mark Bart Jasper Sven Thijs Lars Daan Bram Sem Luuk Jesse Tim Kevin Dirk Arjen Robin Wesley
  Rafael Klaas-Jan Ruud Edwin Jaap Ronald Patrick Clarence Edgar Giovanni Pieter Jordi Quinten Mats Noa Lutsharel Justin
  Romelu Kevin Youri Thibaut Axel Leandro Dries Yannick Arthur Amadou Charles Lois Maarten Jan Jens Koen Wout Hans Johan
  Siebe Joris Bas Rick"""),
  last=W("""de_Jong de_Vries van_den_Berg van_Dijk Bakker Janssen Visser Smit Meijer de_Boer Mulder de_Groot Bos Vos
  Peters Hendriks van_Leeuwen Dekker Brouwer de_Wit Dijkstra Smits de_Graaf van_der_Meer van_der_Linden Kok Jacobs
  de_Haan Vermeulen van_den_Heuvel van_der_Veen van_den_Broek de_Bruijn de_Bruin van_der_Heijden Schouten van_Beek
  Willems van_Wijk Hoekstra Maas Verhoeven Koster van_Dam van_der_Wal Prins Blom Huisman Peeters Maes Claes Goossens
  Wouters De_Smet Dubois Lambert Dupont Mertens Willems Vermeulen Janssens Hazard Lukaku Courtois Tielemans Doku Trossard
  Onana Openda De_Ketelaere Witsel Vertonghen Alderweireld Kompany Castagne Faes Theate Lammens Debast Gakpo Simons
  Reijnders Gravenberch Malen Frimpong Dumfries Aké Verbruggen Timber Weghorst Koopmeiners Schouten Zirkzee Hato"""),
  display="last", double_last_chance=0.0,
  skin=[26, 26, 14, 7, 5, 4, 5, 6, 4, 3],
  texture={"liso": 50, "ondulado": 25, "cacheado": 11, "crespo": 14},
  hair={"loiro": 22, "castanho": 25, "castanho_claro": 18, "castanho_escuro": 16, "preto": 10, "loiro_claro": 7, "ruivo": 2},
  eyes={"azul": 36, "castanho": 24, "verde": 14, "castanho_escuro": 14, "cinza": 10, "mel": 2}, height=3),
 "ja": dict(
  first=W("""Takumi Kaoru Wataru Daichi Ritsu Takefusa Junya Ko Hidemasa Yuto Takehiro Kou Ayase Daizen Keito Hiroki
  Shogo Kyogo Reo Yukinari Ao Kento Shuto Zion Yuki Sota Haruto Ren Hayato Kaito Riku Sho Shunsuke Shinji Keisuke Makoto
  Yasuhito Atsuto Gaku Genki Hiroshi Kenta Koki Masaya Naoki Ryota Satoshi Shota Taiki Takashi Tatsuya Tomoya Yusuke
  Yoshinori Yuya Kazuki Kohei Daiki Tsukasa Ryo Joel Leo"""),
  last=W("""Sato Suzuki Takahashi Tanaka Watanabe Ito Yamamoto Nakamura Kobayashi Kato Yoshida Yamada Sasaki Yamaguchi
  Matsumoto Inoue Kimura Hayashi Shimizu Yamazaki Mori Abe Ikeda Hashimoto Yamashita Ishikawa Nakajima Maeda Fujita Ogawa
  Goto Okada Hasegawa Murakami Kondo Ishii Saito Sakamoto Endo Aoki Fujii Nishimura Fukuda Ota Miura Fujiwara Okamoto
  Matsuda Nakagawa Nakano Harada Ono Tamura Takeuchi Kaneko Wada Nakayama Ishida Ueda Morita Hara Shibata Sakai Kudo
  Minamino Mitoma Kubo Doan Tomiyasu Itakura Ueda Kamada Morita Asano Furuhashi Taniguchi Hatate Machida Suzuki Sugawara"""),
  display="last", double_last_chance=0.0,
  skin=[4, 18, 32, 26, 12, 5, 2, 1, 0, 0],
  texture={"liso": 85, "ondulado": 12, "cacheado": 2, "crespo": 1},
  hair={"preto": 70, "castanho_escuro": 22, "castanho": 6, "tingido_loiro": 2},
  eyes={"castanho_escuro": 85, "castanho": 15}, height=-4),
 "ko": dict(
  first=W("""Heung-min Min-jae Kang-in Hee-chan Gue-sung Jae-sung Woo-yeong In-beom Seung-ho Jun-ho Young-woo Tae-hwan
  Ji-sung Chung-yong Sung-yueng Ki-hun Jin-su Seol-young Hyeon-woo Seung-gyu Ui-jo Jin-ho Dong-gyeong Ji-soo Min-kyu
  Jun-young Young-gwon Chang-hoon Hyun-jun Do-hyeon Jae-won Sang-ho Kyung-won Seung-woo Tae-seok Jun-seo Min-ho Ji-hoon
  Dong-hyun Woo-jin Sung-jin Hyun-soo Jae-hyun Kyu-min Yong-woo Joon-ho Sang-min Dae-won"""),
  last=W("""Kim Lee Park Choi Jung Kang Cho Yoon Jang Lim Han Oh Seo Shin Kwon Hwang Ahn Song Jeon Hong Yoo Ko Moon Yang
  Son Bae Baek Heo Nam Noh Ha Kwak Sung Cha Joo Woo Min Ryu Na Jin Ji Eom Byun Chae Won Cheon Bang"""),
  display="last", double_last_chance=0.0,
  skin=[6, 22, 32, 24, 10, 4, 1, 1, 0, 0],
  texture={"liso": 88, "ondulado": 10, "cacheado": 2, "crespo": 0},
  hair={"preto": 72, "castanho_escuro": 22, "castanho": 5, "tingido_loiro": 1},
  eyes={"castanho_escuro": 88, "castanho": 12}, height=-2),
 "ar_golfo": dict(
  first=W("""Salem Mohammed Abdullah Fahad Saud Salman Yasser Sultan Nawaf Faisal Turki Saleh Ali Hassan Abdulrahman
  Abdulelah Firas Hattan Ayman Mukhtar Riyadh Saad Khalid Majed Nasser Hamad Ahmed Omar Youssef Mahmoud Mostafa Karim
  Akram Almoez Hassan Bassam Boualem Tarek Waleed Ziad Rashid Hamdan Mubarak Ibrahim Marwan Mazen Hussein Amer Ammar
  Mohanad Aymen Zaid Bader Talal Jassim Abdulaziz Musab Eid Ziyad"""),
  last=W("""Al-Dawsari Al-Shahrani Al-Faraj Al-Owais Al-Bulayhi Al-Ghannam Al-Burayk Al-Najei Kanno Al-Shehri Al-Hamdan
  Al-Malki Al-Amri Al-Tambakti Al-Abed Al-Muwallad Al-Harbi Al-Qahtani Al-Zahrani Al-Otaibi Al-Mutairi Al-Ghamdi
  Al-Anazi Al-Shammari Al-Subaie Al-Dosari Al-Rashidi Al-Hajri Al-Kuwari Afif Ali Boudiaf Hassan Khoukhi Al-Haydos
  Al-Sheeb Barsham Salah Elneny Trezeguet Marmoush Hegazi Abdelmonem Fathy Shobeir Hamdi Ashour Zizo Mohamed Eid
  Hussein Natiq Resan Bayesh Amyn Al-Hammadi Mabkhout Khalil Fayez Ali_Mabkhout Al-Ammari Kanaan Jassim Saleh"""),
  display="last", double_last_chance=0.0,
  skin=[1, 4, 10, 18, 22, 20, 12, 7, 4, 2],
  texture={"liso": 30, "ondulado": 35, "cacheado": 25, "crespo": 10},
  hair={"preto": 75, "castanho_escuro": 22, "castanho": 3},
  eyes={"castanho_escuro": 80, "castanho": 16, "mel": 3, "verde": 1}, height=-1),
 "ar_magreb": dict(
  first=W("""Achraf Hakim Youssef Sofyan Azzedine Noussair Bilal Brahim Abdessamad Yassine Romain Nayef Amine Ilias
  Selim Ismael Eliesse Zakaria Soufiane Oussama Anass Abde Chadi Riyad Islam Ramy Said Rayan Hicham Mehdi Karim Nabil
  Adel Aissa Houssem Ayoub Hamza Ilyes Mohamed_Amine Ellyes Wahbi Montassar Anis Ali Aymen Taha Walid Redouane Badr"""),
  last=W("""Hakimi Ziyech En-Nesyri Amrabat Ounahi Mazraoui Saiss Aguerd El_Khannouss Bounou Boufal Sabiri Attiat-Allah
  Ezzalzouli Diaz Adli Akhomach Benjelloun Rahimi Harit Belhanda El_Kaabi Bennacer Mahrez Slimani Bensebaini Mandi
  Aouar Chaibi Belaïli Benrahma Bounedjah Atal Guendouzi Zerrouki Khacef Gouiri Ait-Nouri Msakni Skhiri Laïdouni
  Talbi Meriah Dräger Abdi Sliti Ben_Romdhane Khazri Jaziri Haddadi Benali Bouhaddouz El_Ahmadi Tannane Boussoufa
  El_Arabi Hamdallah Benatia Dirar Fajr Tissoudali Bentaleb Feghouli Taider Ghezzal Benlamri Zeffane"""),
  display="last", double_last_chance=0.0,
  skin=[3, 8, 14, 20, 20, 15, 10, 6, 3, 1],
  texture={"liso": 22, "ondulado": 33, "cacheado": 32, "crespo": 13},
  hair={"preto": 65, "castanho_escuro": 30, "castanho": 5},
  eyes={"castanho_escuro": 70, "castanho": 20, "mel": 6, "verde": 4}, height=0),
 "ng": dict(
  first=W("""Victor Ademola Samuel Alex Wilfred Kelechi Moses Calvin Frank Joe Ola Semi Raphael Terem Taiwo Paul Leon
  Chidozie Kenneth Bright Ahmed Stanley Fisayo Tolu Chidera Cyriel Akor Zaidu Bruno Kevin Emmanuel Chinedu Chukwuemeka
  Ifeanyi Obinna Oluwaseun Babatunde Adebayo Kehinde Segun Uche Ikechukwu Nnamdi Olamide Tobi Femi Daniel Gabriel Jordan
  Mohammed Thomas Kudus Mohammed_Salisu Antoine Jordan Inaki Abdul Fatawu Ernest Osman Tariq Kamaldeen Daniel_Amartey"""),
  last=W("""Osimhen Lookman Chukwueze Ndidi Iheanacho Iwobi Simon Bassey Onyeka Aina Troost-Ekong Ajayi Moffi Boniface
  Awoniyi Dennis Onuachu Okoye Nwabali Uzoho Ekong Musa Mikel Okocha Kanu Yobo Martins Ameobi Babayaro Oliseh Amokachi
  Okafor Eze Nwankwo Obi Adeyemi Ogunleye Adewale Balogun Okonkwo Uche Nnadi Chukwu Ibe Ezeh Olayinka Akinwunmi Oyelaran
  Abubakar Bello Danjuma Yusuf Ibrahim Sani Lawal Abdullahi Partey Kudus Ayew Semenyo Salisu Fatawu Sulemana Djiku Ati-Zigi
  Mensah Boateng Asamoah Appiah Owusu Gyan Essien Muntari Annan Baffour Amartey Kyereh Nuamah Afriyie"""),
  display="last", double_last_chance=0.0,
  skin=[0, 0, 0, 0, 1, 3, 10, 26, 34, 26],
  texture={"liso": 0, "ondulado": 2, "cacheado": 10, "crespo": 88},
  hair={"preto": 92, "castanho_escuro": 6, "tingido_loiro": 2},
  eyes={"castanho_escuro": 92, "castanho": 8}, height=0),
 "af_fr": dict(
  first=W("""Sadio Kalidou Idrissa Ismaïla Édouard Nicolas Pape Iliman Cheikhou Lamine Habib Boulaye Krépin Nampalys
  Formose Abdou Moussa Mamadou Ibrahima Sébastien Franck Wilfried Serge Simon Jean-Philippe Ousmane Seko Odilon Evan
  Willy Karl Hilaire Vincent André-Frank Bryan Carlos Christian Nicolas_Jackson Samuel Didier Salomon Yaya Kolo Gervinho
  Max-Alain Seydou Aliou Alassane Amadou Cheick Souleymane Abdoulaye Bamba Moustapha Pathé Malick Assane Youssouf"""),
  last=W("""Mané Koulibaly Gueye Sarr Mendy Diallo Ndiaye Diatta Dia Camara Kouyaté Sabaly Jakobs Cissé Diouf Diop Ba
  Seck Fall Ndao Niang Sow Badji Haller Kessié Aurier Zaha Pépé Adingra Fofana Sangaré Konan Boga Seri Singo Kossounou
  Ndicka Bailly Drogba Touré Kalou Gradel Aboubakar Choupo-Moting Onana Anguissa Mbeumo Toko_Ekambi Ngamaleu Castelletto
  Wooh Ntcham Hongla Tolo Oyongo Kunde Song Eto'o Mbia Njie Bassogog Moukoko Traoré Coulibaly Konaté Doumbia Keita
  Sissoko Dembélé Kanté Bakayoko Sylla Barry Soumah Kamara Bangoura"""),
  display="last", double_last_chance=0.0,
  skin=[0, 0, 0, 0, 0, 2, 8, 24, 36, 30],
  texture={"liso": 0, "ondulado": 1, "cacheado": 9, "crespo": 90},
  hair={"preto": 93, "castanho_escuro": 5, "tingido_loiro": 2},
  eyes={"castanho_escuro": 93, "castanho": 7}, height=1),
 "af_sul": dict(
  first=W("""Percy Teboho Themba Lyle Ronwen Siyabonga Thapelo Evidence Mothobi Aubrey Khuliso Sphephelo Relebohile
  Elias Oswin Mihlali Bongokuhle Thabang Sipho Lebogang Kamohelo Bradley Jayden Keagan Tshepo Mandla Bafana Siyanda
  Lucky Itumeleng Benni Steven Doctor Teko Kagisho Neo Lehlohonolo Mxolisi Sifiso Lungelo
  Thabo Kabelo Tumelo Katlego Lwandile Siphesihle Andile Bongani Sibusiso Thulani Nkosinathi Zakhele Vusi Musa"""),
  last=W("""Tau Mokoena Zwane Foster Williams Sibisi Morena Makgopa Mvala Modiba Mudau Mayambela Mofokeng Mbule
  Appollis Hlongwane Xulu Ngcobo Dlamini Nkosi Khumalo Mthembu Zulu Ndlovu Mahlangu Mokoena Maluleke Shabalala Pienaar
  McCarthy Parker Mphela Kekana Masilela Letsholonyane Modise Sithole Nkomo Mabaso Radebe Fortune Ntshangase"""),
  display="last", double_last_chance=0.0,
  skin=[4, 4, 3, 3, 4, 6, 12, 22, 24, 18],
  texture={"liso": 8, "ondulado": 6, "cacheado": 12, "crespo": 74},
  hair={"preto": 88, "castanho_escuro": 10, "castanho": 2},
  eyes={"castanho_escuro": 88, "castanho": 10, "verde": 1, "azul": 1}, height=-1),
 "balcas": dict(
  first=W("""Luka Ivan Mateo Joško Marcelo Andrej Mario Josip Borna Lovro Dominik Ante Nikola Martin Igor Petar Duje
  Bruno Toma Marko Dejan Domagoj Vedran Milan Dušan Aleksandar Sergej Filip Strahinja Nemanja Saša Lazar Veljko Uroš
  Vanja Stefan Miloš Luka_Jović Darko Zoran Nenad Branislav Dragan Goran Bojan Srđan Tomislav Kristijan"""),
  last=W("""Modrić Kovačić Perišić Gvardiol Brozović Kramarić Livaković Sosa Stanišić Majer Baturina Sučić Pašalić
  Budimir Šutalo Erlić Vlašić Ivanušec Juranović Mandžukić Rakitić Lovren Ćorluka Srna Olić Kalinić Petković Vida
  Mitrović Vlahović Tadić Milinković-Savić Gudelj Kostić Pavlović Milenković Lukić Živković Samardžić Ilić Babić
  Jović Veljković Mladenović Stojković Rajković Nedeljković Birmančević Lazović Matić Ivanović Vidić Stanković Kolarov
  Horvat Kovač Babić Marić Novak Jurić Knežević Vuković Marković Petrović Nikolić Đorđević Popović Stojanović Pavić"""),
  display="last", double_last_chance=0.0,
  skin=[24, 32, 22, 12, 5, 2, 1, 1, 1, 0],
  texture={"liso": 60, "ondulado": 28, "cacheado": 10, "crespo": 2},
  hair={"castanho_escuro": 34, "castanho": 26, "preto": 18, "castanho_claro": 12, "loiro": 9, "ruivo": 1},
  eyes={"castanho": 32, "azul": 24, "verde": 16, "castanho_escuro": 18, "cinza": 8, "mel": 2}, height=3),
 "nordico": dict(
  first=W("""Erling Martin Alexander Sander Kristoffer Mohamed Oscar Antonio Jørgen Fredrik Andreas Christian Pierre-Emile
  Rasmus Kasper Joachim Simon Thomas Mikkel Jonas Victor Morten Mathias Anders Jesper Emil Viktor Dejan Alexander_Isak
  Lucas Gustaf Hugo Isak Robin Sebastian Albin Ludwig Jens Mattias Linus Elias Filip Leo Oliver Patrik Henrik Magnus
  Ola Kjetil Stian Håkon Sondre Tobias"""),
  last=W("""Haaland Ødegaard Sørloth Berg Ajer Elyounoussi Bobb Nusa Strand_Larsen Aursnes Thorstvedt Nyland Østigård
  Eriksen Højbjerg Hjulmand Schmeichel Andersen Christensen Kristensen Maehle Damsgaard Dolberg Wind Højlund Bah Isaksen
  Nørgaard Delaney Poulsen Larsen Jensen Nielsen Hansen Pedersen Olsen Rasmussen Sørensen Johansson Andersson Karlsson
  Nilsson Eriksson Larsson Olsson Persson Svensson Gustafsson Pettersson Lindelöf Kulusevski Gyökeres Forsberg Elanga
  Ekdal Olsen Hien Lindström Ayari Bergvall Holm Gudmundsson Sigurdsson Johnsen Solbakken Berge"""),
  display="last", double_last_chance=0.0,
  skin=[44, 30, 10, 5, 3, 2, 2, 2, 1, 1],
  texture={"liso": 66, "ondulado": 22, "cacheado": 6, "crespo": 6},
  hair={"loiro": 32, "loiro_claro": 14, "castanho_claro": 22, "castanho": 18, "castanho_escuro": 8, "ruivo": 4, "preto": 2},
  eyes={"azul": 52, "cinza": 14, "verde": 14, "castanho": 14, "castanho_escuro": 6}, height=3),
 "eslavo": dict(
  first=W("""Robert Piotr Wojciech Jakub Kamil Łukasz Krzysztof Arkadiusz Jan Mateusz Przemysław Bartosz Sebastian
  Paweł Michał Tomasz Karol Adam Nicola Oleksandr Mykhailo Artem Andriy Viktor Illia Vitaliy Roman Ruslan Heorhiy Mykola
  Taras Yevhen Serhiy Bohdan Anatoliy Volodymyr Dmytro Maksym Denys Valeriy Yaroslav Oleh Yuriy"""),
  last=W("""Lewandowski Zieliński Szczęsny Kiwior Bednarek Milik Świderski Piątek Frankowski Zalewski Moder Cash
  Skorupski Glik Krychowiak Grosicki Błaszczykowski Piszczek Kowalski Nowak Wiśniewski Wójcik Kamiński Kowalczyk
  Zając Szymański Woźniak Dąbrowski Kozłowski Jankowski Mazur Kwiatkowski Krawczyk Mudryk Zinchenko Dovbyk Tsyhankov
  Yaremchuk Malinovskyi Sudakov Trubin Lunin Zabarnyi Mykolenko Shaparenko Yarmolenko Konoplyanka Stepanenko Sydorchuk
  Shevchenko Rebrov Tymoshchuk Bondarenko Kovalenko Tkachenko Kravchenko Oliynyk Shevchuk Polishchuk Lysenko Marchenko
  Kaczmarek Grabowski Pawlak Michalski Wróbel Jabłoński Majewski Olszewski Stępień Malinowski Górski Rutkowski Sikora Baran
  Savchenko Melnyk Boyko Kravets Moroz Ponomarenko Rudenko Shapoval Hrytsenko Pavlenko"""),
  display="last", double_last_chance=0.0,
  skin=[36, 34, 16, 7, 3, 2, 1, 1, 0, 0],
  texture={"liso": 68, "ondulado": 24, "cacheado": 7, "crespo": 1},
  hair={"castanho_claro": 24, "castanho": 26, "loiro": 20, "castanho_escuro": 18, "loiro_claro": 6, "preto": 5, "ruivo": 1},
  eyes={"azul": 36, "cinza": 16, "verde": 16, "castanho": 22, "castanho_escuro": 10}, height=2),
 "tr": dict(
  first=W("""Arda Hakan Kerem Kenan Orkun İsmail Ferdi Barış Mert Uğurcan Merih Abdülkerim Zeki Salih Yusuf Cengiz
  Okay İrfan Can Kaan Enes Emre Burak Ozan Semih Cenk Oğuzhan Berkay Bertuğ Altay Çağlar Mehmet Ahmet Mustafa Hasan Ali
  Halil Murat Serdar Selçuk Arda_Güler Volkan Rıdvan Eren Doğukan Yunus Berat"""),
  last=W("""Güler Çalhanoğlu Aktürkoğlu Yıldız Kökçü Kahveci Kadıoğlu Yılmaz Günok Çakır Demiral Bardakcı Çelik Özcan
  Akaydın Ünder Yokuşlu Kahveci Ayhan Müldür Elmalı Tosun Kutlu Akgün Ünal Dursun Aydın Kaya Demir Şahin Çelik Arslan
  Doğan Kılıç Aslan Öztürk Kurt Özdemir Erdoğan Koç Turan Polat Korkmaz Özkan Şimşek Yavuz Bulut Güneş Bayram Taşkın"""),
  display="last", double_last_chance=0.0,
  skin=[6, 14, 24, 24, 16, 9, 4, 2, 1, 0],
  texture={"liso": 45, "ondulado": 35, "cacheado": 16, "crespo": 4},
  hair={"preto": 48, "castanho_escuro": 38, "castanho": 11, "castanho_claro": 3},
  eyes={"castanho_escuro": 52, "castanho": 30, "mel": 8, "verde": 7, "azul": 3}, height=0),
 "fa": dict(
  first=W("""Mehdi Sardar Alireza Saman Milad Ehsan Hossein Majid Saeid Morteza Ali Mohammad Ramin Shojae Vahid Karim
  Saleh Omid Allahyar Reza Amir Hamed Abbos Eldor Jaloliddin Abdukodir Otabek Oston Jamshid Khojimat Odiljon Igor
  Abbosbek Rustam Sherzod Dostonbek Akmal Bobur Azizbek Behruz"""),
  last=W("""Taremi Azmoun Beiranvand Jahanbakhsh Ghoddos Ezatolahi Gholizadeh Mohammadi Hosseini Pouraliganji
  Kanaani Moharrami Nourollahi Karimi Rezaeian Hajsafi Cheshmi Torabi Sayyadmanesh Shekari Daei Karimi Ansarifard
  Shomurodov Masharipov Khusanov Fayzullaev Abdikholikov Urunov Shukurov Alikulov Ashurmatov Nasrullaev Yusupov
  Hamrobekov Suyunov Sergeev Ergashev Tursunov Rakhimov Juraev Nematov Sayfiev Eshmurodov Kholmatov Mirzaev"""),
  display="last", double_last_chance=0.0,
  skin=[6, 16, 24, 24, 16, 8, 3, 2, 1, 0],
  texture={"liso": 50, "ondulado": 34, "cacheado": 14, "crespo": 2},
  hair={"preto": 70, "castanho_escuro": 26, "castanho": 4},
  eyes={"castanho_escuro": 70, "castanho": 22, "mel": 4, "verde": 4}, height=0),
}

# Cores de cabelo / olhos (hex) — também exportadas em scripts/data/appearance_ids.gd

# Nomes/apelidos distintivos de jogadores reais famosos: removidos para o gerador nunca "recriar" uma pessoa real.
BANNED = set(W("""
Gabigol Kaká Ronaldinho Robinho Raphinha Cafu Hulk Deco Bebeto Didi Vavá Pato Kaio_Jorge Zé_Roberto Zé_Rafael Matheuzinho
Richarlison Estêvão Dalot Palhinha Quaresma Nani Patrício Carvalhal Vitinha Busquets Puyol Iniesta Zubimendi Oyarzabal
Arrizabalaga Pedri Gavi Isco Koke Ansu Lamine Mikel_Oyarzabal Dani_Olmo Joselu Aymeric Yeremy Di_María De_Paul Otamendi
Mac_Allister Lo_Celso Dybala Higuaín Agüero Tagliafico Lautaro Cavani Valverde Bentancur Arrascaeta Muslera Godín Forlán
Recoba Lugano Pellistri Ugarte Nández Viña Coates Pezzella Lionel Edinson Darwin Giorgian Luis_Alberto Hirving Radamel James
Yerry Davinson Duván Jhon_Jáder Keylor Orbelín Estupiñán Hincapié Caicedo Plata Aránguiz Medel Isla Valdivia Brereton Suazo
Advíncula Lapadula Gallese Almirón Enciso Rondón Soteldo Machís Navas Waston Antuna Lainez Raúl Edson Sterling Rashford Saka
Rice Kane Bellingham Trippier Bukayo Kalvin Ezri Eberechi Jarrod Weston Gio Sergiño Antonee Bastoni Barella Chiesa Donnarumma
Locatelli Scamacca Raspadori Dimarco Frattesi Calafiori Retegui Tonali Zaniolo Spinazzola Bonucci Chiellini Gianluigi Moise
Destiny Kimmich Goretzka Musiala Wirtz Havertz Rüdiger Sané Gnabry Tah Raum Mittelstädt Undav Füllkrug Andrich Schlotterbeck
Marc-André Ilkay Leroy Xherdan Granit Breel Manuel_Akanji Youssoufa Armel Mbappé Griezmann Giroud Lloris Pavard Varane
Rabiot Tchouaméni Camavinga Koundé Saliba Upamecano Kolo_Muani Thuram Coman Dembélé Maignan Zaïre-Emery Cherki Barcola Olise
Doué Guendouzi Kylian Kingsley Randal Dayot Désiré Khéphren Jean-Clair Zinedine Bafétimbi Hazard Lukaku Courtois Tielemans
Doku Trossard Onana Openda De_Ketelaere Witsel Vertonghen Alderweireld Kompany Castagne Faes Theate Lammens Debast Gakpo
Simons Reijnders Gravenberch Malen Frimpong Dumfries Aké Verbruggen Timber Weghorst Koopmeiners Zirkzee Hato Virgil Frenkie
Matthijs Memphis Denzel Tijjani Jurriën Lutsharel Romelu Thibaut Arjen Klaas-Jan Clarence Micky Dries Minamino Mitoma Doan
Tomiyasu Furuhashi Hatate Takefusa Kaoru Ritsu Hidemasa Takehiro Ayase Kyogo Daizen Zion Shinji Keisuke Yasuhito Atsuto
Heung-min Min-jae Kang-in Hee-chan Gue-sung Ji-sung Chung-yong Sung-yueng Al-Dawsari Al-Shahrani Al-Faraj Al-Owais Kanno
Salah Elneny Trezeguet Marmoush Afif Al-Haydos Mabkhout Ali_Mabkhout Hegazi Zizo Hakimi Ziyech En-Nesyri Amrabat Ounahi
Mazraoui Saiss Aguerd Bounou Boufal Mahrez Slimani Bensebaini Bennacer Aouar Ait-Nouri Gouiri Msakni Skhiri Khazri Belhanda
El_Kaabi Achraf Riyad Osimhen Lookman Chukwueze Ndidi Iheanacho Iwobi Troost-Ekong Boniface Awoniyi Onuachu Okocha Kanu Yobo
Mikel Babayaro Oliseh Amokachi Partey Kudus Semenyo Salisu Fatawu Essien Muntari Gyan Ati-Zigi Ayew Kelechi Ademola
Mohammed_Salisu Inaki Kamaldeen Daniel_Amartey Mané Koulibaly Haller Kessié Aurier Zaha Pépé Drogba Yaya Kolo Gervinho Didier
Choupo-Moting Anguissa Mbeumo Toko_Ekambi Eto'o Moukoko Kanté Sadio Kalidou Idrissa Ismaïla Édouard Iliman Cheikhou Krépin
Seko Odilon André-Frank Nicolas_Jackson Salomon Max-Alain Pathé Percy Teboho Themba Lyle Ronwen Evidence Relebohile Oswin
Benni Doctor Teko Lehlohonolo Tau Pienaar McCarthy Appollis Mbule Modrić Kovačić Perišić Gvardiol Brozović Kramarić Livaković
Mandžukić Rakitić Lovren Srna Mitrović Vlahović Tadić Milinković-Savić Kostić Vidić Kolarov Jović Baturina Sučić Budimir Joško
Haaland Ødegaard Sørloth Eriksen Højbjerg Schmeichel Højlund Lindelöf Kulusevski Gyökeres Forsberg Elanga Ekdal Nusa Bobb
Strand_Larsen Damsgaard Dolberg Wind Hjulmand Delaney Maehle Thorstvedt Aursnes Erling Pierre-Emile Alexander_Isak
Lewandowski Zieliński Szczęsny Kiwior Bednarek Milik Świderski Piątek Frankowski Zalewski Glik Krychowiak Grosicki
Błaszczykowski Piszczek Mudryk Zinchenko Dovbyk Tsyhankov Yaremchuk Malinovskyi Sudakov Trubin Lunin Zabarnyi Mykolenko
Shaparenko Yarmolenko Konoplyanka Shevchenko Rebrov Tymoshchuk Güler Çalhanoğlu Aktürkoğlu Kökçü Kadıoğlu Demiral Ünder
Arda_Güler Kenan Taremi Azmoun Beiranvand Jahanbakhsh Ghoddos Ezatolahi Gholizadeh Pouraliganji Shomurodov Masharipov
Khusanov Fayzullaev Daei Ansarifard
"""))
