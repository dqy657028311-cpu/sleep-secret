import 'package:flutter/material.dart';

import '../../../../domain/analysis/session_insights.dart';
import '../../../../domain/models/recording_session.dart';
import '../../../core/l10n/l10n_context.dart';
import '../../../core/theme.dart';
import '../../../core/widgets/charts.dart';
import '../../../core/widgets/section_card.dart';

/// 趋势图的日期区间预设档位。默认选中 [lastMonth]（最近一个月）。
enum TrendRangePreset {
  last7Days,
  lastMonth,
  last3Months,
  all,
  custom,
}

/// 趋势卡片测试锚点。
abstract final class TrendKeys {
  static ValueKey<String> presetChip(TrendRangePreset preset) =>
      ValueKey('trend-range-${preset.name}');

  static const ValueKey<String> customRangeButton =
      ValueKey('trend-range-custom');

  static const ValueKey<String> activeRangeText =
      ValueKey('trend-active-range-text');
}

/// 跨晚趋势卡片（支持按日期区间筛选，默认展示最近一个月报告）。
///
/// 回答「我在变好吗」。参考线用**使用者自己的平均值**，不用固定的
/// "医学阈值"——鼾声指数多少算严重，取决于个人基线和临床背景，
/// 没有依据去定义一个通用阈值，画一条线反而会误导。
class TrendCard extends StatefulWidget {
  const TrendCard({
    super.key,
    required this.sessions,
    this.referenceDate,
  });

  final List<RecordingSession> sessions;

  /// 计算「近7天 / 近1个月 / 近3个月」时的锚点日期。
  ///
  /// 线上为 null（取当天 `DateTime.now()`）；测试可注入固定日期以保证断言不随日历漂移。
  final DateTime? referenceDate;

  @override
  State<TrendCard> createState() => _TrendCardState();
}

class _TrendCardState extends State<TrendCard> {
  /// 默认筛选最近一个月（含当天往前 30 天）。
  TrendRangePreset _preset = TrendRangePreset.lastMonth;
  DateTimeRange? _customRange;

  DateTime _today() {
    final raw = widget.referenceDate ?? DateTime.now();
    return DateTime(raw.year, raw.month, raw.day);
  }

  /// 当前生效的起止日期（null 表示「全部」不设限）。
  DateTimeRange? _effectiveRange() {
    final today = _today();
    return switch (_preset) {
      TrendRangePreset.last7Days => DateTimeRange(
          start: DateTime(today.year, today.month, today.day - 6),
          end: today,
        ),
      TrendRangePreset.lastMonth => DateTimeRange(
          start: DateTime(today.year, today.month, today.day - 30),
          end: today,
        ),
      TrendRangePreset.last3Months => DateTimeRange(
          start: DateTime(today.year, today.month, today.day - 90),
          end: today,
        ),
      TrendRangePreset.all => null,
      TrendRangePreset.custom => _customRange ??
          DateTimeRange(
            start: DateTime(today.year, today.month, today.day - 30),
            end: today,
          ),
    };
  }

  Future<void> _pickCustomRange(
    BuildContext context,
    List<TrendPoint> allPoints,
  ) async {
    final today = _today();
    final earliestNight = allPoints.first.night;
    final latestNight = allPoints.last.night;

    final earliestDay = DateTime(
      earliestNight.year,
      earliestNight.month,
      earliestNight.day,
    );
    final latestDay = DateTime(
      latestNight.year,
      latestNight.month,
      latestNight.day,
    );

    final fiveYearsAgo = DateTime(today.year - 5, 1, 1);
    final firstDate =
        earliestDay.isBefore(fiveYearsAgo) ? earliestDay : fiveYearsAgo;
    final lastDate = latestDay.isAfter(today) ? latestDay : today;

    final current = _effectiveRange() ??
        DateTimeRange(start: earliestDay, end: latestDay);
    final clampedStart =
        current.start.isBefore(firstDate) ? firstDate : current.start;
    final clampedEnd = current.end.isAfter(lastDate)
        ? lastDate
        : (current.end.isBefore(clampedStart) ? clampedStart : current.end);

    final picked = await showDateRangePicker(
      context: context,
      firstDate: firstDate,
      lastDate: lastDate,
      initialDateRange: DateTimeRange(start: clampedStart, end: clampedEnd),
    );
    if (picked == null || !mounted) return;

    setState(() {
      _preset = TrendRangePreset.custom;
      _customRange = DateTimeRange(
        start: DateTime(
          picked.start.year,
          picked.start.month,
          picked.start.day,
        ),
        end: DateTime(
          picked.end.year,
          picked.end.month,
          picked.end.day,
        ),
      );
    });
  }

  static String _formatDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y/$m/$day';
  }

  static String _formatShortDate(DateTime d) {
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$m/$day';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    // 全部历史里一晚可计分的记录都没有时，整张卡不渲染。
    final allPoints = buildTrend(widget.sessions, maxNights: null);
    if (allPoints.isEmpty) return const SizedBox.shrink();

    // 全部历史只有唯一一晚时，沿用简洁单晚提示。
    if (allPoints.length == 1 && _preset == TrendRangePreset.lastMonth) {
      final range = _effectiveRange();
      final inDefault = buildTrend(
        widget.sessions,
        maxNights: null,
        startDate: range?.start,
        endDate: range?.end,
      );
      if (inDefault.length == 1) {
        return SectionCard(
          title: l10n.trendTitle,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildFilterBar(context, allPoints, range),
              const SizedBox(height: 12),
              Text(
                l10n.trendSingleNight,
                style: theme.textTheme.bodySmall
                    ?.copyWith(color: AppColors.textDim),
              ),
            ],
          ),
        );
      }
    }

    final range = _effectiveRange();
    final points = buildTrend(
      widget.sessions,
      maxNights: null,
      startDate: range?.start,
      endDate: range?.end,
    );
    final summary = summarizeTrend(points);

    if (summary == null || points.length < 2) {
      return SectionCard(
        title: l10n.trendTitle,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildFilterBar(context, allPoints, range),
            const SizedBox(height: 12),
            Text(
              points.isEmpty ? l10n.trendRangeEmpty : l10n.trendSingleNight,
              style:
                  theme.textTheme.bodySmall?.copyWith(color: AppColors.textDim),
            ),
          ],
        ),
      );
    }

    final subtitle = _preset == TrendRangePreset.custom
        ? l10n.trendSubtitleCustomRange(
            summary.nights,
            summary.averageScore.toStringAsFixed(0),
          )
        : l10n.trendSubtitle(
            summary.nights,
            summary.averageScore.toStringAsFixed(0),
          );

    return SectionCard(
      title: l10n.trendTitle,
      subtitle: subtitle,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildFilterBar(context, allPoints, range),
          const SizedBox(height: 14),
          TrendChart(
            points: points,
            threshold: summary.averageScore,
            thresholdLabel: l10n.trendYourAverage,
            unit: l10n.scoreUnitSuffix,
            // 评分是 0–100 的固定量表，固定纵轴才方便跨晚比较。
            maxValue: 100,
          ),
          const SizedBox(height: 16),
          MetricRow(
            children: [
              MetricTile(
                value: summary.averageScore.toStringAsFixed(0),
                unit: l10n.scoreUnitSuffix,
                label: l10n.trendAverage,
              ),
              MetricTile(
                value: summary.bestScore.toStringAsFixed(0),
                unit: l10n.scoreUnitSuffix,
                label: l10n.trendBestNight,
                valueColor: AppColors.statusGood,
              ),
              MetricTile(
                value: summary.worstScore.toStringAsFixed(0),
                unit: l10n.scoreUnitSuffix,
                label: l10n.trendWorstNight,
                valueColor: AppColors.statusCritical,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _ChangeNote(summary: summary),
        ],
      ),
    );
  }

  Widget _buildFilterBar(
    BuildContext context,
    List<TrendPoint> allPoints,
    DateTimeRange? activeRange,
  ) {
    final theme = Theme.of(context);
    final l10n = context.l10n;

    final presets = <(TrendRangePreset, String)>[
      (TrendRangePreset.last7Days, l10n.trendRange7d),
      (TrendRangePreset.lastMonth, l10n.trendRange1m),
      (TrendRangePreset.last3Months, l10n.trendRange3m),
      (TrendRangePreset.all, l10n.trendRangeAll),
    ];

    final customSelected = _preset == TrendRangePreset.custom;
    final customLabel = customSelected && _customRange != null
        ? '${_formatShortDate(_customRange!.start)} – ${_formatShortDate(_customRange!.end)}'
        : l10n.trendRangeCustom;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final (preset, labelText) in presets)
              _RangeChip(
                key: TrendKeys.presetChip(preset),
                label: labelText,
                selected: _preset == preset,
                onTap: () => setState(() => _preset = preset),
              ),
            _RangeChip(
              key: TrendKeys.customRangeButton,
              label: customLabel,
              icon: Icons.date_range_outlined,
              selected: customSelected,
              onTap: () => _pickCustomRange(context, allPoints),
            ),
          ],
        ),
        if (activeRange != null) ...[
          const SizedBox(height: 6),
          Text(
            '${_formatDate(activeRange.start)} – ${_formatDate(activeRange.end)}',
            key: TrendKeys.activeRangeText,
            style: theme.textTheme.labelSmall?.copyWith(
              color: AppColors.textDim,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ],
    );
  }
}

class _RangeChip extends StatelessWidget {
  const _RangeChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final fg = selected ? AppColors.accent : AppColors.textDim;
    final bg = selected
        ? AppColors.accent.withValues(alpha: 0.16)
        : AppColors.surfaceHigh;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(8),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: selected
                  ? AppColors.accent.withValues(alpha: 0.6)
                  : Colors.transparent,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 13, color: fg),
                const SizedBox(width: 4),
              ],
              Text(
                label,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                      color: fg,
                      fontWeight:
                          selected ? FontWeight.w600 : FontWeight.normal,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// 把"变好还是变差"写成一句话。
///
/// 刻意不给方向加"健康建议"式的措辞——单看鼾声时长变化说明不了
/// 健康问题，只陈述数据本身。
class _ChangeNote extends StatelessWidget {
  const _ChangeNote({required this.summary});

  final TrendSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final delta = summary.changeFromFirst;
    final (text, color, icon) = summary.improving
        ? (
            context.l10n.trendDeltaUp(delta.abs().toStringAsFixed(0)),
            AppColors.statusGood,
            Icons.trending_up
          )
        : summary.worsening
            ? (
                context.l10n.trendDeltaDown(delta.abs().toStringAsFixed(0)),
                AppColors.statusCritical,
                Icons.trending_down
              )
            : (context.l10n.trendDeltaFlat, AppColors.textDim, Icons.trending_flat);

    return Row(
      children: [
        Icon(icon, size: 16, color: color),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(color: color),
          ),
        ),
        Text(
          context.l10n.trendTotalNights(summary.nights),
          style: theme.textTheme.labelSmall?.copyWith(color: AppColors.textDim),
        ),
      ],
    );
  }
}
