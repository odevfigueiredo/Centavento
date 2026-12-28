import 'package:budget/database/tables.dart';
import 'package:budget/lume/play_access.dart';
import 'package:budget/widgets/centaventoGlyph.dart';

// The original app shipped categories 1..11. Keep their identities when a
// backup is restored. 0 is the system category for balance corrections.
const _starter = [
  ('2', 'Alimentação', 'Food', 'food', null, 0),
  ('4', 'Transporte', 'Transport', 'transport', null, 1),
  ('6', 'Casa', 'Home', 'home', null, 2),
  ('5', 'Lazer', 'Leisure', 'leisure', null, 3),
  ('11', 'Renda', 'Income', 'income', null, 4),
  ('cv-market', 'Mercado', 'Groceries', 'groceries', '2', 0),
  ('cv-dining', 'Restaurante', 'Dining out', 'food', '2', 1),
  ('cv-fuel', 'Combustível', 'Fuel', 'fuel', '4', 0),
  ('cv-energy', 'Energia', 'Electricity', 'utilities', '6', 0),
];

const _legacyIds = {
  '0',
  '1',
  '2',
  '3',
  '4',
  '5',
  '6',
  '7',
  '8',
  '9',
  '10',
  '11'
};

bool isIncludedCategory(String id) =>
    _legacyIds.contains(id) || _starter.any((item) => item.$1 == id);

bool canRenameCategory(Plan plan, String? id) =>
    id == null || plan.fullStyle || !isIncludedCategory(id);

List<TransactionCategory> starterCategories({required bool portuguese}) {
  final now = DateTime.now();
  return [
    for (final (id, pt, en, glyph, parent, position) in _starter)
      TransactionCategory(
        categoryPk: id,
        name: portuguese ? pt : en,
        iconName: centaventoCategoryIconName(glyph),
        dateCreated: now,
        dateTimeModified: null,
        mainCategoryPk: parent,
        order: position,
        income: id == '11',
      ),
  ];
}
