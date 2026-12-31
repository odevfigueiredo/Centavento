import 'widget_data.dart';

const balanceGrid = '4x2';
const widgetGrids = <PanelKind, List<String>>{
  PanelKind.Balance: ['2x1', '4x2', '4x3'],
  PanelKind.Goal: ['2x2', '4x2', '4x3'],
  PanelKind.Budget: ['2x2', '4x2', '4x3'],
  PanelKind.Upcoming: ['2x2', '4x2', '4x3'],
  PanelKind.Next: ['2x2', '4x2', '4x3'],
  PanelKind.Late: ['2x1', '3x2', '4x3'],
  PanelKind.Today: ['2x1', '2x2', '4x2'],
  PanelKind.Due: ['3x2', '4x2', '4x3'],
  PanelKind.Review: ['2x1', '4x1', '4x2'],
  PanelKind.Quick: ['1x1', '2x1', '4x1'],
  PanelKind.Flow: ['3x2', '4x2', '4x3'],
  PanelKind.WeekChart: ['3x2', '4x2', '4x3'],
  PanelKind.MonthChart: ['3x2', '4x2', '4x3'],
};

String gridLabel(String grid) => grid.replaceFirst('x', '×');
bool canPinGrid(PanelKind kind, String grid, {required bool plus}) =>
    widgetGrids[kind]!.contains(grid) &&
    (plus || (kind == PanelKind.Balance && grid == balanceGrid));
