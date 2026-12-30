/// 一次具体的定时监测窗口（开始与结束的绝对墙钟时刻）。
class ScheduleWindow {
  const ScheduleWindow({required this.start, required this.end});

  final DateTime start;
  final DateTime end;

  Duration get duration => end.difference(start);

  /// [time] 是否落在该时间区间内（左闭右开 `[start, end)`）。
  bool contains(DateTime time) => !time.isBefore(start) && time.isBefore(end);

  @override
  bool operator ==(Object other) =>
      other is ScheduleWindow && other.start == start && other.end == end;

  @override
  int get hashCode => Object.hash(start, end);
}

/// 按时间区间自动检测打鼾的定时配置。
///
/// 起止时间以「自 00:00 起的分钟数」（`0..1439`）表示，使领域层保持纯 Dart，
/// 不依赖 Flutter UI 的 `TimeOfDay`。同时支持跨零点区间（如 `23:00 – 07:00`）
/// 与同日区间（如 `13:00 – 14:00` 午休打鼾监测）。
class RecordingSchedule {
  const RecordingSchedule({
    this.enabled = false,
    this.startMinutes = defaultStartMinutes,
    this.endMinutes = defaultEndMinutes,
    this.repeatDaily = true,
  });

  /// 默认开始时间：23:00。
  static const int defaultStartMinutes = 23 * 60;

  /// 默认结束时间：07:00。
  static const int defaultEndMinutes = 7 * 60;

  /// 是否开启按时间区间自动监测。
  final bool enabled;

  /// 每日开始时间（0..1439）。
  final int startMinutes;

  /// 每日结束时间（0..1439）。
  final int endMinutes;

  /// 是否每天重复监测。
  ///
  /// - `true`：每天在该时间段自动开始并在结束时间自动停止保存报告；
  /// - `false`：仅单次监测，在完成一次区间监测后自动关闭 [enabled]。
  final bool repeatDaily;

  int get _clampedStart => startMinutes.clamp(0, 1439);
  int get _clampedEnd => endMinutes.clamp(0, 1439);

  int get startHour => _clampedStart ~/ 60;
  int get startMinute => _clampedStart % 60;

  int get endHour => _clampedEnd ~/ 60;
  int get endMinute => _clampedEnd % 60;

  /// 起止时间不能相同（否则区间长度为 0）。
  bool get isValidRange => _clampedStart != _clampedEnd;

  /// 是否跨越零点到次日（例如 `23:00 – 07:00`）。
  bool get spansMidnight => _clampedEnd < _clampedStart;

  /// 单次监测区间的总时长。
  Duration get windowDuration {
    if (!isValidRange) return Duration.zero;
    final diff = _clampedEnd > _clampedStart
        ? (_clampedEnd - _clampedStart)
        : (1440 - _clampedStart + _clampedEnd);
    return Duration(minutes: diff);
  }

  String get formattedStart => formatMinutesOfDay(_clampedStart);
  String get formattedEnd => formatMinutesOfDay(_clampedEnd);

  static String formatMinutesOfDay(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, 1439);
    final h = (clamped ~/ 60).toString().padLeft(2, '0');
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  /// 计算相对于 [now] 当前正在进行中、或紧接着即将到来的时间窗口。
  ///
  /// 依次检查锚定在昨天、今天、明天起点的三个候选窗口：第一个 `end > now`
  /// 的窗口必然要么当前正处于区间内（`window.contains(now)` 为 true），
  /// 要么是下一次即将触发的窗口（`now.isBefore(window.start)` 为 true）。
  ScheduleWindow? currentOrNextWindow(DateTime now) {
    if (!isValidRange) return null;
    final sh = startHour;
    final sm = startMinute;
    final eh = endHour;
    final em = endMinute;
    final crossDay = spansMidnight;

    for (final dayOffset in const [-1, 0, 1]) {
      final start = DateTime(now.year, now.month, now.day + dayOffset, sh, sm);
      final end = DateTime(
        now.year,
        now.month,
        now.day + dayOffset + (crossDay ? 1 : 0),
        eh,
        em,
      );
      if (end.isAfter(now)) {
        return ScheduleWindow(start: start, end: end);
      }
    }
    return null;
  }

  RecordingSchedule copyWith({
    bool? enabled,
    int? startMinutes,
    int? endMinutes,
    bool? repeatDaily,
  }) =>
      RecordingSchedule(
        enabled: enabled ?? this.enabled,
        startMinutes: (startMinutes ?? this.startMinutes).clamp(0, 1439),
        endMinutes: (endMinutes ?? this.endMinutes).clamp(0, 1439),
        repeatDaily: repeatDaily ?? this.repeatDaily,
      );

  @override
  bool operator ==(Object other) =>
      other is RecordingSchedule &&
      other.enabled == enabled &&
      other._clampedStart == _clampedStart &&
      other._clampedEnd == _clampedEnd &&
      other.repeatDaily == repeatDaily;

  @override
  int get hashCode =>
      Object.hash(enabled, _clampedStart, _clampedEnd, repeatDaily);
}
