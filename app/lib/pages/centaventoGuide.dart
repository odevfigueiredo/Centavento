import 'package:flutter/material.dart';

class CentaventoGuide extends StatelessWidget {
  const CentaventoGuide({super.key, this.backup = false});

  final bool backup;
  static const topics = [
    (
      Icons.edit_outlined,
      'Primeiro lançamento',
      'Toque no botão de escrita na barra inferior. Escolha receita ou despesa, preencha o valor, a conta e a categoria. Confira a data e salve. Abra o Extrato para revisar o saldo.'
    ),
    (
      Icons.event_available_outlined,
      'Compras e contas futuras',
      'Para agendar uma despesa, informe o vencimento e deixe o lançamento como não pago. Quando pagar, marque a despesa em Por vir. Ao duplicar, confira a data e o estado de pagamento da nova cópia.'
    ),
    (
      Icons.account_tree_outlined,
      'Categorias e subcategorias',
      'Em Mais, procure Categorias. Selecione uma categoria para organizar os detalhes em subcategorias. No Plus, escolha uma cor, um ícone ou um emoji para identificar cada grupo.'
    ),
    (
      Icons.notifications_active_outlined,
      'Smart Sync no Android',
      'Em Mais, procure Smart Sync. Leia como as notificações serão usadas antes de permitir o acesso. Selecione os bancos e comece pelo modo assistido. Confira o valor, a conta e a categoria antes de confirmar. Se o lançamento já existir, ignore a sugestão.'
    ),
    (
      Icons.backup_outlined,
      'Backup e restauração',
      'Em Mais, abra Backup e sincronização e escolha Seus dados. Use Salvar em outra pasta e guarde o arquivo em local privado. No Android, para usar o Drive, toque em Salvar via Android, abra o menu de pastas e escolha sua conta do Drive. Aguarde o envio.\n\nPara restaurar, faça uma cópia dos dados atuais, toque em Importar backup e selecione o arquivo. A restauração pode substituir os dados deste aparelho.'
    ),
    (
      Icons.auto_awesome_outlined,
      'Movimento e efeitos',
      'Em Configurações, abra Movimento e efeitos. Escolha o nível de animação. O Plus permite ajustar a velocidade, a resposta ao toque e as transições de telas, abas e painéis. As opções de acessibilidade do aparelho têm prioridade.'
    ),
    (
      Icons.verified_user_outlined,
      'Conta e privacidade',
      'Os lançamentos ficam no aparelho até você escolher um meio de exportação ou sincronização. Entrar na conta do Centavento permite consultar o plano. Para transferir seus registros, use uma cópia de segurança ou o seu servidor. Nunca compartilhe códigos de acesso ou arquivos de backup com o suporte.'
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Scaffold(
        appBar: AppBar(title: const Text('Manual do aplicativo')),
        body: SafeArea(
            child: Center(
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 620),
                    child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 10, 16, 32),
                        children: [
                          Card(
                              color: colors.primaryContainer,
                              child: Padding(
                                  padding: const EdgeInsets.all(18),
                                  child: Text('Como usar o Centavento',
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleLarge
                                          ?.copyWith(
                                              color:
                                                  colors.onPrimaryContainer)))),
                          for (final i in (backup
                              ? [4, 0, 1, 2, 3, 5, 6]
                              : List.generate(topics.length, (i) => i)))
                            Card(
                                clipBehavior: Clip.antiAlias,
                                child: ExpansionTile(
                                    key: PageStorageKey('help-$i'),
                                    initiallyExpanded: i == (backup ? 4 : 0),
                                    leading: Icon(topics[i].$1,
                                        color: colors.primary),
                                    title: Text(topics[i].$2),
                                    shape: const Border(),
                                    collapsedShape: const Border(),
                                    childrenPadding: const EdgeInsets.fromLTRB(
                                        18, 4, 18, 20),
                                    children: [
                                      SelectableText(topics[i].$3,
                                          style: Theme.of(context)
                                              .textTheme
                                              .bodyLarge
                                              ?.copyWith(height: 1.45))
                                    ])),
                        ])))));
  }
}
