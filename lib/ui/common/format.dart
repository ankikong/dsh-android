/// 相对时间的统一中文格式（不引入 intl 的 locale 初始化）。
String relativeTime(DateTime time, {DateTime? now}) {
  final t = time.toLocal();
  final n = (now ?? DateTime.now()).toLocal();
  final diff = n.difference(t);
  if (diff.isNegative) return '刚刚';
  if (diff.inMinutes < 1) return '刚刚';
  if (diff.inMinutes < 60) return '${diff.inMinutes} 分钟前';
  if (diff.inHours < 24 && n.day == t.day) return '${diff.inHours} 小时前';
  final today = DateTime(n.year, n.month, n.day);
  final day = DateTime(t.year, t.month, t.day);
  final days = today.difference(day).inDays;
  if (days == 1) return '昨天';
  if (days < 7) return '$days 天前';
  if (n.year == t.year) return '${t.month}月${t.day}日';
  return '${t.year}年${t.month}月${t.day}日';
}

String clockTime(DateTime time) {
  final t = time.toLocal();
  return '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';
}

String formatBytes(int? bytes) {
  if (bytes == null) return '';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / 1024 / 1024).toStringAsFixed(1)} MB';
}

/// 工具参数/结果里常见的凭据只遮显示，不改原数据。
String maskSecrets(String text) {
  var out = text.replaceAllMapped(
    RegExp(r'(token=)[A-Za-z0-9_\-\.]+'),
    (m) => '${m[1]}••••',
  );
  out = out.replaceAllMapped(
    RegExp(r'(Bearer\s+)[A-Za-z0-9_\-\.]+', caseSensitive: false),
    (m) => '${m[1]}••••',
  );
  out = out.replaceAllMapped(
    RegExp(r'(sk-[A-Za-z0-9_\-]{8})[A-Za-z0-9_\-]+'),
    (m) => '${m[1]}••••',
  );
  return out;
}

String formatTokens(int n) {
  String trimZeros(String text) {
    if (!text.contains('.')) return text;
    var end = text.length;
    while (text[end - 1] == '0') {
      end--;
    }
    if (text[end - 1] == '.') end--;
    return text.substring(0, end);
  }

  final sign = n < 0 ? '-' : '';
  final value = n.abs();
  if (value < 1000) return '$sign$value';
  if (value < 1000000) {
    final k = value / 1000;
    final text = trimZeros(
      k >= 100 ? k.toStringAsFixed(0) : k.toStringAsFixed(1),
    );
    if (text != '1000') return '$sign${text}K';
  }
  return '$sign${trimZeros((value / 1000000).toStringAsFixed(2))}M';
}

String formatPercent(double fraction) {
  if (fraction > 0 && fraction < 0.01) return '<1%';
  return '${(fraction * 100).round()}%';
}

String formatDuration(Duration duration) {
  final seconds = duration.inSeconds;
  if (seconds < 60) return '$seconds 秒';
  final minutes = seconds ~/ 60;
  final rest = seconds % 60;
  if (minutes < 60) return rest == 0 ? '$minutes 分' : '$minutes 分 $rest 秒';
  final hours = minutes ~/ 60;
  final min = minutes % 60;
  return min == 0 ? '$hours 小时' : '$hours 小时 $min 分';
}

/// 路径最后一段；`/` 和 `\` 都算分隔符，没有分隔符时返回原值。
String basenameOf(String path) {
  final slash = path.lastIndexOf('/');
  final backslash = path.lastIndexOf('\\');
  final at = slash > backslash ? slash : backslash;
  return at < 0 ? path : path.substring(at + 1);
}
