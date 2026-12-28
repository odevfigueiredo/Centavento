import 'package:budget/lume/custom_dashboard_painter.dart'
    show DashboardChartType;
import 'package:budget/lume/play_access.dart';

extension DashboardChartAccess on DashboardChartType {
  Plan get minimumPlan => switch (this) {
        DashboardChartType.line ||
        DashboardChartType.balance ||
        DashboardChartType.donut =>
          Plan.free,
        _ => Plan.plus,
      };
}

extension ChartCount on Plan {
  int get chartCount => DashboardChartType.values
      .where((chart) => permits(chart.minimumPlan))
      .length;
}
