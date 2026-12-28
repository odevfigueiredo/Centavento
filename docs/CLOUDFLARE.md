# Centavento 1.0 • Verificador no Cloudflare Workers

A edição de teste usa um Worker com banco D1, autenticação Google e acesso opcional à pasta privada do Drive. As despesas, os arquivos de backup e os extratos não passam pelo Worker. O programa envia ao servidor a sessão e os comprovantes necessários para consultar o Google Play. Os tokens de compra e renovação do Drive ficam cifrados no D1. O e-mail permanece legível para identificar a conta.

## Conferir localmente

Use Node.js 24 e npm. Em play-worker, rode `npm ci --ignore-scripts` e `npm test`. A suíte usa Miniflare e um D1 local, gera credenciais efêmeras e substitui as respostas do Google. Dispensa acesso ao Cloud e transações. O Worker não importa pacotes em produção.

## Implantar um ambiente próprio de teste

1. No seu projeto Google, habilite Google Play Android Developer API e Google Drive API. Configure um cliente OAuth web externo com os testadores cadastrados, o e-mail de suporte e retorno HTTPS exato na rota /callback do Worker. Declare openid, userinfo.email e drive.appdata. O último só é solicitado no fluxo de Drive. Em teste, o Google [limita a validade da renovação com Drive a sete dias](https://developers.google.com/identity/protocols/oauth2#expiration).
2. Use uma conta de serviço própria com acesso restrito ao seu aplicativo no Play Console para consultar compras e reconhecer pedidos. Adapte o e-mail permitido, pacote e produtos em src/play.mjs e nos testes. Se criar uma distribuição independente, atualize também os identificadores e links no cliente, na política, no servidor e no verificador de compilação.
3. Em play-worker, faça `npx wrangler login` e `npx wrangler d1 create NOME_DO_BANCO`. Copie wrangler.example.jsonc para wrangler.local.jsonc. Defina os nomes de Worker e banco, ID do banco, endereço HTTPS sem barra final, e-mail de teste e um identificador próprio para LIMITER. Mantenha STAGE em internal e ENABLE_BILLING como string false. Deixe WEB_ORIGIN vazio se não houver um portal com origem HTTPS confiável.
4. Aplique `npx wrangler d1 migrations apply NOME_DO_BANCO --remote -c wrangler.local.jsonc` e publique com `npx wrangler deploy -c wrangler.local.jsonc`. Configure cada segredo por entrada protegida com `npx wrangler secret put NOME -c wrangler.local.jsonc`. Evite parâmetros com valores, logs detalhados, histórico do shell e arquivos de configuração públicos.
5. GOOGLE_CLIENT_ID e GOOGLE_CLIENT_SECRET correspondem ao cliente web. PLAY_CREDENTIALS é o JSON compacto da conta de serviço com client_email, private_key_id e private_key. STORAGE_KEY é uma chave aleatória de 32 bytes em Base64, exclusiva deste banco. A troca sem migração inviabiliza a leitura dos tokens existentes. Nunca inclua esses segredos no Flutter, em variáveis comuns do Worker ou no repositório.
6. Depois de ativar o catálogo correto, mude ENABLE_BILLING para a string true e publique novamente. Confira GET /health com status ok, pacote correto, billing e testPurchases verdadeiros. Use `npx wrangler logout` ao terminar. A rota /health confere infraestrutura e catálogo, sem simular uma compra.
7. Na versão Android interna, autentique a conta de teste. Teste separadamente a conexão ao Drive com um banco fictício e a restauração do backup. Use somente [instrumentos de teste do Play](https://developer.android.com/google/play/billing/test?hl=pt-br). Interrompa a operação se o método aparecer como real. O filtro de recibos no servidor atua depois da tela de compra.

## Separação de ambientes

O código de login é de uso único, vinculado ao dispositivo que iniciou a conexão e válido por três minutos. A sessão dura até 30 dias. A rotina diária remove registros vencidos. A exclusão da conta remove sessões, códigos e recibos no banco ativo. A exclusão de uma conta não cancela a assinatura na loja nem apaga arquivos guardados pelo usuário no Drive.

Para produção use outro Worker, outro banco, outros segredos e cliente OAuth publicado. Revise os limites e custos de [Workers](https://developers.cloudflare.com/workers/platform/pricing/) e [D1](https://developers.cloudflare.com/d1/platform/pricing/), a retenção de backups, política pública e termos dos SDKs. Com STAGE igual a production, /health deve informar testPurchases falso. Gere uma nova versão do aplicativo com endereço próprio, sem a opção LicenseTest. Nunca promova este servidor interno alterando seu modo no mesmo banco.
