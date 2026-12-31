# Centavento em telas grandes

[Voltar à página do projeto](../README.md) · Android 1.0 (30) · Figueiredo Motion

As imagens usam registros fictícios. O mesmo mês aparece em dois tamanhos de tela, com os temas claro e escuro do aplicativo.

## Quanto sobrou no mês?

O gráfico acompanha o saldo ao longo dos dias. No exemplo, entraram R$ 5.880,00 e saíram R$ 2.868,85. A diferença de R$ 3.011,15 aparece no cartão da conta.

![Painel do Centavento no tema claro, com o gráfico diário, o fluxo mensal e o saldo da conta](painel.webp)

## De onde veio esse valor?

O extrato agrupa os lançamentos por dia. Cada linha mostra o nome, a categoria e o valor. Toque em um lançamento com descrição ou anexo para abrir os detalhes. Use **Editar lançamento** e ative **Parcelado** para dividir uma despesa comum em parcelas mensais. O primeiro vencimento mantém os anexos da compra.

![Extrato no tema escuro com o resumo do mês e os lançamentos por data](extrato.webp)

## No celular

[Saldo do mês](inicio.webp) · [Gastos por categoria](graficos.webp) · [Contas a vencer](agenda.webp) · [Smart Sync](sync.webp)

## Widgets do Android

No Centavento, abra **Mais → Widgets do Android**. Toque nos tamanhos para comparar as prévias com dados fictícios. Confirme a inclusão no Android e toque no widget para configurar os dados. Se o aparelho pedir a inclusão manual, mantenha pressionada uma área livre da tela inicial e abra **Widgets → Centavento**.

O Grátis mostra o Saldo da conta principal em 4×2, com estilo fixo. Os dados ficam ocultos até você escolher **Exibir dados na tela inicial**. O bloqueio do app mantém os valores ocultos.

O Plus inclui 13 widgets com três opções de tamanho inicial para cada um. A grade final depende do aparelho. Escolha um dos seis fundos, inclusive transparente, e use uma paleta, a cor do app ou cores próprias. É possível ocultar bordas e ícones e ajustar a posição, a visibilidade e o tamanho de cada texto de 80% a 130%.

Nos gráficos de 7 dias e 6 meses, toque nas barras para alternar entre gastos e renda. Toque no valor para abrir o extrato filtrado. Nos demais widgets, um toque abre o atalho. Para personalizar um widget do Plus, dê dois toques ou mantenha pressionado e escolha **Editar** quando o Android oferecer essa ação. Você também pode entrar em **Mais → Widgets do Android** e selecionar o widget instalado.

| Widget | Tamanhos iniciais |
|---|---|
| Saldo | 2×1, 4×2, 4×3 |
| Metas, Orçamento, Por vir, Por vir do próximo mês | 2×2, 4×2, 4×3 |
| Vencimentos, Fluxo do mês, Gráfico de 7 dias e Gráfico de 6 meses | 3×2, 4×2, 4×3 |
| Atrasados | 2×1, 3×2, 4×3 |
| Gastos de hoje | 2×1, 2×2, 4×2 |
| Smart Sync | 2×1, 4×1, 4×2 |
| Novo lançamento | 1×1, 2×1, 4×1 |

| Por vir | Metas |
|---|---|
| ![Por vir em 4×3](../app/android/app/src/main/res/drawable-nodpi/cv_sample_upcoming_4x3.png) | ![Metas em 4×3](../app/android/app/src/main/res/drawable-nodpi/cv_sample_goal_4x3.png) |

## Auditoria visual

Para a capa, renderizamos o painel em 1360 × 850 e a tela de aparência em 390 × 779 com dados fictícios da [versão 1.0 (18)](https://github.com/odevfigueiredo/Centavento/tree/play-1.0-18). O painel mostra o mesmo saldo e fluxo mensal da galeria. A tela de aparência mostra o tema Esmeralda do plano Grátis.

## Plano de evolução

Na versão 1.0 (30), os testes automatizados cobrem a recuperação do Plus, a expiração do acesso e os atalhos dos widgets. Ainda é importante conferir os gestos em diferentes telas iniciais do Android. A compatibilidade das bibliotecas de cobrança com a GPLv3 continua sem confirmação.

[Privacidade](https://odevfigueiredo.github.io/Centavento/privacidade.html) · [Exclusão de conta e dados](https://odevfigueiredo.github.io/Centavento/exclusao.html) · [Suporte](mailto:figueiredomotion@gmail.com) · [Versões e código-fonte](https://odevfigueiredo.github.io/Centavento/fontes.html)
