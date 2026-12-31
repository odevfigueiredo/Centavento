package br.com.jonatha.lume

import android.appwidget.AppWidgetProvider

// A pinned widget gets its initial grid from the selected Android provider.
// The original receivers keep all existing home-screen IDs across updates.
internal val widgetSizes: Map<Panel, Map<String, Class<out AppWidgetProvider>>> = mapOf(
    Panel.Balance to mapOf("2x1" to BalanceWidget2x1::class.java, "4x2" to BalanceWidget::class.java, "4x3" to BalanceWidget4x3::class.java),
    Panel.Goal to mapOf("2x2" to GoalWidget::class.java, "4x2" to GoalWidget4x2::class.java, "4x3" to GoalWidget4x3::class.java),
    Panel.Budget to mapOf("2x2" to BudgetWidget::class.java, "4x2" to BudgetWidget4x2::class.java, "4x3" to BudgetWidget4x3::class.java),
    Panel.Upcoming to mapOf("2x2" to UpcomingWidget2x2::class.java, "4x2" to UpcomingWidget4x2::class.java, "4x3" to UpcomingWidget::class.java),
    Panel.Next to mapOf("2x2" to NextWidget2x2::class.java, "4x2" to NextWidget4x2::class.java, "4x3" to NextWidget::class.java),
    Panel.Late to mapOf("2x1" to LateWidget2x1::class.java, "3x2" to LateWidget::class.java, "4x3" to LateWidget4x3::class.java),
    Panel.Today to mapOf("2x1" to TodayWidget2x1::class.java, "2x2" to TodayWidget::class.java, "4x2" to TodayWidget4x2::class.java),
    Panel.Due to mapOf("3x2" to DueWidget3x2::class.java, "4x2" to DueWidget4x2::class.java, "4x3" to DueWidget::class.java),
    Panel.Review to mapOf("2x1" to ReviewWidget2x1::class.java, "4x1" to ReviewWidget::class.java, "4x2" to ReviewWidget4x2::class.java),
    Panel.Quick to mapOf("1x1" to QuickWidget1x1::class.java, "2x1" to QuickWidget2x1::class.java, "4x1" to QuickWidget::class.java),
    Panel.WeekChart to mapOf("3x2" to WeekChartWidget3x2::class.java, "4x2" to WeekChartWidget::class.java, "4x3" to WeekChartWidget4x3::class.java),
    Panel.MonthChart to mapOf("3x2" to MonthChartWidget3x2::class.java, "4x2" to MonthChartWidget::class.java, "4x3" to MonthChartWidget4x3::class.java),
    Panel.Flow to mapOf("3x2" to FlowWidget3x2::class.java, "4x2" to FlowWidget::class.java, "4x3" to FlowWidget4x3::class.java)
)

class BalanceWidget2x1 : CentaventoWidget(Panel.Balance)
class BalanceWidget4x3 : CentaventoWidget(Panel.Balance)
class GoalWidget4x2 : CentaventoWidget(Panel.Goal)
class GoalWidget4x3 : CentaventoWidget(Panel.Goal)
class BudgetWidget4x2 : CentaventoWidget(Panel.Budget)
class BudgetWidget4x3 : CentaventoWidget(Panel.Budget)
class UpcomingWidget2x2 : CentaventoWidget(Panel.Upcoming)
class UpcomingWidget4x2 : CentaventoWidget(Panel.Upcoming)
class NextWidget2x2 : CentaventoWidget(Panel.Next)
class NextWidget4x2 : CentaventoWidget(Panel.Next)
class LateWidget2x1 : CentaventoWidget(Panel.Late)
class LateWidget4x3 : CentaventoWidget(Panel.Late)
class TodayWidget2x1 : CentaventoWidget(Panel.Today)
class TodayWidget4x2 : CentaventoWidget(Panel.Today)
class DueWidget3x2 : CentaventoWidget(Panel.Due)
class DueWidget4x2 : CentaventoWidget(Panel.Due)
class ReviewWidget2x1 : CentaventoWidget(Panel.Review)
class ReviewWidget4x2 : CentaventoWidget(Panel.Review)
class QuickWidget1x1 : CentaventoWidget(Panel.Quick)
class QuickWidget2x1 : CentaventoWidget(Panel.Quick)
class WeekChartWidget3x2 : CentaventoWidget(Panel.WeekChart)
class WeekChartWidget : CentaventoWidget(Panel.WeekChart)
class WeekChartWidget4x3 : CentaventoWidget(Panel.WeekChart)
class MonthChartWidget3x2 : CentaventoWidget(Panel.MonthChart)
class MonthChartWidget : CentaventoWidget(Panel.MonthChart)
class MonthChartWidget4x3 : CentaventoWidget(Panel.MonthChart)
class FlowWidget3x2 : CentaventoWidget(Panel.Flow)
class FlowWidget4x3 : CentaventoWidget(Panel.Flow)
