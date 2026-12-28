<p align="center">
  <img src="app/assets/branding/centavento.png" width="72" alt="" />
</p>

<h1 align="center">Centavento</h1>

<p align="center">Acompanhe o que entrou, o que saiu e as contas que ainda vão vencer.</p>

<p align="center">
  <a href="https://github.com/odevfigueiredo/Centavento/tree/play-1.0-18">Android 1.0 (18)</a> ·
  <a href="docs/FONTE_ANDROID.md">Compilação</a> ·
  <a href="apresentacao/GALERIA.md">Galeria</a> ·
  <a href="https://odevfigueiredo.github.io/Centavento-Play/privacidade.html">Privacidade</a> ·
  <a href="mailto:figueiredomotion@gmail.com">Suporte</a>
</p>

<p align="center">
  <a href="apresentacao/GALERIA.md"><img src="apresentacao/centavento.webp" width="100%" alt="Cada centavo conta. O painel do Centavento mostra o saldo disponível e as contas a vencer. Ao lado, gráficos mostram as despesas por categoria e a evolução do saldo." /></a>
</p>

## Finanças no aparelho

O Centavento é um aplicativo de finanças pessoais da **Figueiredo Motion**. Você pode começar sem criar uma conta e usar o extrato mesmo sem conexão.

- **Acompanhe o mês.** Confira o saldo, compare entradas e saídas e veja quais categorias pesam mais no orçamento.
- **Planeje os pagamentos.** Reabra uma conta paga ou duplique o lançamento para o próximo mês sem alterar o original.
- **Revise as sugestões do Smart Sync.** No Android, escolha quais aplicativos podem fornecer notificações. No modo assistido, você decide o que entra no extrato.
- **Escolha onde guardar os dados.** Importe um histórico em CSV, salve cópias locais e restaure um arquivo da pasta que preferir. A integração com o Google Drive é opcional e requer autorização.

<p align="center">
  <a href="apresentacao/inicio.webp"><img src="apresentacao/inicio.webp" width="24%" alt="Saldo e fluxo mensal" /></a>
  <a href="apresentacao/graficos.webp"><img src="apresentacao/graficos.webp" width="24%" alt="Gastos agrupados por categoria" /></a>
  <a href="apresentacao/agenda.webp"><img src="apresentacao/agenda.webp" width="24%" alt="Próximos vencimentos" /></a>
  <a href="apresentacao/sync.webp"><img src="apresentacao/sync.webp" width="24%" alt="Sugestões pendentes de revisão no Smart Sync" /></a>
  <br />
  <em>Telas do aplicativo com dados fictícios · <a href="apresentacao/GALERIA.md">Ver também em telas grandes</a></em>
</p>

## Edição do Google Play

A versão **1.0, código 18**, está em teste interno. O plano Grátis inclui lançamentos, categorias predefinidas, gráficos, planejamento e backup local. O Plus amplia os limites e libera opções de personalização, gráficos adicionais e automação do Smart Sync. O serviço desta edição aceita somente comprovantes de teste.

A [tag `play-1.0-18`](https://github.com/odevfigueiredo/Centavento/tree/play-1.0-18) contém os 932 arquivos do [pacote de fontes correspondente](https://raw.githubusercontent.com/odevfigueiredo/Centavento-Play/main/fontes/Centavento-Play-1.0-18-Billing-Interno-fonte.zip). A página inicial e a galeria foram acrescentadas separadamente na branch `main`.

| Referência | Valor |
| --- | --- |
| Pacote Android | `br.com.figueiredomotion.centavento` |
| Configuração da edição | [COMPILACAO.json](COMPILACAO.json) |
| SHA-256 do ZIP original | `23fdf5f99ca59d5cd172c0d163c305a161a0801653734e178fd9cfa82c4cc10b` |

## Como executar localmente

Com Flutter 3.24.5 e o ambiente Android configurado, use estes comandos para abrir a edição local em um dispositivo de desenvolvimento.

```sh
git clone --branch play-1.0-18 https://github.com/odevfigueiredo/Centavento.git
cd Centavento/app
flutter pub get
flutter run
```

Para reproduzir as opções da edição da loja, consulte o [guia de compilação para Android](docs/FONTE_ANDROID.md). O [guia do servidor](docs/CLOUDFLARE.md) explica como testar a validação de compras com respostas simuladas. As chaves de assinatura e as credenciais do serviço ficam fora do repositório.

## Licença e contato

O Centavento é distribuído sob a [GNU GPLv3](LICENSE). Consulte os [créditos e avisos de modificação](NOTICE.md) e os [avisos das dependências Android](app/assets/legal/Android.txt) e do [Google Play Billing](app/assets/legal/Android-Billing.txt).

[Figueiredo Motion](mailto:figueiredomotion@gmail.com) · [Privacidade](https://odevfigueiredo.github.io/Centavento-Play/privacidade.html) · [Exclusão de conta e dados](https://odevfigueiredo.github.io/Centavento-Play/exclusao.html) · [Arquivo de versões](https://odevfigueiredo.github.io/Centavento-Play/fontes.html)
