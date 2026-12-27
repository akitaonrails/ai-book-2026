---
id: como-ler
chapter: "Como ler este livro"
sources: []
refs_projects: []
blog_commit: "cc8b467dd4d6d3b5c57fad6bb6fae70ec5839a01"
---

# Como ler este livro {#sec-como-ler .unnumbered}

<!-- src: original -->
O melhor jeito de ler este livro é em ordem, do começo ao fim. Ele conta os meses de fevereiro a outubro de 2026, em que eu coloquei a inteligência artificial à prova quase todo dia, e a história tem uma sequência. Primeiro o que essa coisa é, depois o que ela fez nas minhas mãos, como medir, onde ela é perigosa e o que tudo isso quer dizer pro seu trabalho. Um conceito explicado no começo é usado sem cerimônia lá na frente.

Mas eu sei que muita gente chega aqui com uma preocupação específica e pouca paciência pra esperar o livro inteiro pela resposta. Tudo bem. Cada parte responde a uma pergunta que ouvi muito, e dá pra pular direto pra ela.

## Se você tem pressa

<!-- src: original -->
Se você chegou com uma pergunta específica, estes são os capítulos que respondem a ela. Cada um dá pra ler sozinho.

- E o meu emprego? O @sec-ch18 e o @sec-ch19b; pra mudanças na empresa, o @sec-ch19; pra próximos passos, o epílogo (@sec-epilogo). As três bolhas do @sec-apbolhas mostram o padrão de outras crises.
- Tem alguém ali dentro? Vem aí uma superinteligência? O @sec-ch01, o @sec-ch14 e o @sec-ch20.
- Você é gestor e estão te vendendo uma transformação com IA? O @sec-ch14, o @sec-ch19 e as listas de conferência do @sec-apC.
- É seguro deixar a IA mexer nas suas coisas? Ela espiona? O @sec-ch15, o @sec-ch17 e o kit mínimo do @sec-apB.
- Dá pra construir uma IA dessas em casa, ou é coisa de gênio? O @sec-ch13b, com o modelo que eu treinei do zero numa placa de vídeo, e depois o @sec-apestudar.
- Só curiosidade, ou vontade de boas histórias? O @sec-ch01, o @sec-ch05, o @sec-ch15 e os dois interlúdios (@sec-interlude1 e @sec-interlude2).

<!-- src: original -->
Se você programa, os bastidores que eu tirei dos capítulos pra não cansar quem não programa estão num apêndice próprio (@sec-aptecnico): depuração passo a passo, contas de hardware, nomes de [biblioteca]{.gls} e a mecânica dos testes.

<!-- src: original -->
Entre as partes há dois interlúdios, mais curtos e mais leves, pra respirar. Os apêndices, no fim, guardam o que atrapalharia a narrativa:

- um passeio opcional pela mecânica da máquina, sem matemática, e uma lista curta de livros e vídeos pra quem quiser aprender a mecânica de verdade (@sec-apleituras);
- um guia curto de como estudar com a IA do lado (@sec-apestudar) e as três bolhas que eu atravessei, lado a lado e com os números de cada uma (@sec-apbolhas);
- uma linha do tempo, do [transformer]{.gls} de 2017 até outubro de 2026;
- um kit mínimo pra usar agentes de IA com segurança;
- a ferramenta de memória pra agentes que eu construí ao longo do ano;
- duas listas curtas pra conferir um [benchmark]{.gls} ou um anúncio;
- os bastidores técnicos, pra quem programa.

Se você pular, vai tropeçar de vez em quando num termo ou num personagem que apareceu antes. O texto indica o capítulo onde ele foi explicado, e o glossário cobre o resto.

## Um retrato de outubro de 2026

<!-- src: original -->
Este livro foi fechado em outubro de 2026. A história se passa entre fevereiro e outubro daquele ano, e as datas aparecem completas de propósito: "em março de 2026", nunca "recentemente".

<!-- src: original -->
Os nomes de modelos e produtos vão envelhecer rápido. Quando você ler isto, Claude Opus 4.5, GPT-5.5 ou Kimi K3 provavelmente vão soar como os carros de um romance antigo: dizem em que época a história se passa, e ninguém lê o romance pra escolher carro. Os mecanismos por baixo mudam bem mais devagar. Como um modelo de linguagem gera texto, por que ele esquece o que vocês combinaram, por que concorda com você, por que um agente sem supervisão faz besteira: é isso que eu quero que você leve daqui.

<!-- src: original -->
Com os números vale o mesmo cuidado. Preço, nota de benchmark, quantidade de memória, posição num ranking: cada um é uma foto tirada num mês específico, e o texto diz qual. Uma nota de setembro de 2026 conta o que aconteceu em setembro de 2026, e só.

## Glossário, referências e fontes

<!-- src: original -->
Cada termo técnico é explicado numa frase simples na primeira vez que aparece. Pra ajudar quem pula capítulos ou simplesmente esquece, os termos técnicos vêm marcados com um sublinhado pontilhado, como [token]{.gls}. A marca leva ao Glossário (@sec-glossario), no fim do livro, onde cada termo tem uma definição curta em português comum.

<!-- src: original -->
Siglas aparecem por extenso na primeira vez que surgem no livro, e daí em diante só a sigla. Muitas são em inglês, porque é assim que a área fala; o glossário traduz.

<!-- src: original -->
Quando eu afirmo um fato que não saiu da minha própria experiência, como uma data, o número de um estudo ou a frase de um executivo, ele vem com autor e ano entre parênteses. Isso aponta pras Referências (@sec-bibliografia), no fim do livro, com título, data e endereço de cada fonte. O livro inteiro repete um conselho que vale pra mim também: confira a fonte em vez de confiar em quem está falando.

<!-- src: original -->
Este livro nasceu de artigos que publiquei no meu blog ao longo de 2026. Reescrevi tudo pra quem não programa, cortei código e repetição, e juntei textos que tratavam do mesmo assunto em semanas diferentes. Se você quiser ler a versão original de um capítulo, com o contexto e a data de cada texto, o apêndice de Fontes (@sec-fontes) lista os artigos de origem, capítulo por capítulo.

<!-- src: original -->
Os diagramas foram desenhados pro livro. Algumas ilustrações foram geradas por IA sob a minha direção, e cada uma está identificada nos Créditos das imagens (@sec-creditos), junto com o crédito das fotos de terceiros. Um livro sobre IA que escondesse onde usou IA estaria fazendo exatamente o que ele critica.

<!-- src: original -->
Falta um aviso antes do primeiro capítulo. Tem uma parte do assunto que eu deixei de fora de propósito, e você merece saber qual é antes de começar.
