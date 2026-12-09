/// 回复正文里的链接目标。
///
/// 照着 dsh-Go 的两处实现移植：
/// * `app/lib/state/artifacts.dart`：`resolveWorkspaceLink` / `_drivePath`；
/// * `app/lib/ui/chat/render/markdown_body.dart`：`linkToOpen` /
///   `workspaceLinkPath` / `bareDomainLink`。
///
/// 只做纯解析，不碰 Flutter；打开预览和浏览器在 markdown_link_actions.dart。
library;

import 'package:dsh_client/dsh_client.dart';

/// 一个 Markdown 链接点击后要去的地方。
sealed class MarkdownLinkTarget {
  const MarkdownLinkTarget();
}

/// 工作区里的文件（或目录，交给预览页说明）。
final class MarkdownFileTarget extends MarkdownLinkTarget {
  const MarkdownFileTarget(this.path, {this.site});

  /// 已按会话工作目录展开的路径；工作目录未知时可能是相对路径。
  final String path;

  /// 链接写成裸域名（`example.com`）时它同时是网址：工作区里真有同名
  /// 文件就开文件，否则问一句再开浏览器。
  final Uri? site;
}

/// 明确的外链。只有 http / https / mailto 能到这里。
final class MarkdownWebTarget extends MarkdownLinkTarget {
  const MarkdownWebTarget(this.uri);

  final Uri uri;
}

/// 不打开：锚点、查询串、`javascript:` / `intent:` / `tel:` 等。
final class MarkdownIgnoredTarget extends MarkdownLinkTarget {
  const MarkdownIgnoredTarget();
}

/// 把 [url] 分类；[baseDir] 是相对路径的起点（会话 cwd，或预览页里
/// 当前 Markdown 文件所在目录）。
MarkdownLinkTarget classifyMarkdownLink(String url, {String? baseDir}) {
  // 显式的 http / https / mailto 永远按网页/邮件处理，绝不落到文件预览。
  final external = externalLinkTarget(url);
  if (external != null) return MarkdownWebTarget(external);

  final path = resolveWorkspaceLink(url, baseDir: baseDir);
  if (path == null) return const MarkdownIgnoredTarget();

  final site = bareDomainLink(url);
  // 裸域名也可能是工作区里的同名文件；这里先把两条路都带出去。
  return MarkdownFileTarget(path, site: site);
}

/// `example.com`、`www.example.com/docs`、`github.io`：写成网址但没有
/// `https://` 的链接，补成 https URL；其余（包括 `notes.md`、`main.py`
/// 这类文件名）返回 null。
Uri? bareDomainLink(String url) {
  var target = url.trim();
  if (target.startsWith('<') && target.endsWith('>')) {
    target = target.substring(1, target.length - 1).trim();
  }
  if (target.isEmpty || target.contains(RegExp(r'\s'))) return null;
  final uri = Uri.tryParse(target);
  if (uri == null || uri.hasScheme || uri.hasAuthority) return null;
  // 按链接里写的 host 判断：Uri 会把开头的 `./` 吃掉，那就成了路径。
  final end = target.indexOf(RegExp('[/?#]'));
  final host = (end < 0 ? target : target.substring(0, end)).toLowerCase();
  final labels = host.split('.');
  if (labels.length < 2 || !labels.every(_hostLabel.hasMatch)) return null;
  final ending = labels.last;
  if (!RegExp(r'^[a-z]{2,}$').hasMatch(ending) ||
      _fileEndings.contains(ending)) {
    return null;
  }
  final site =
      ending.length == 2 ||
      _siteEndings.contains(ending) ||
      labels.first == 'www';
  return site ? Uri.tryParse('https://$target') : null;
}

/// 外链白名单：回复是模型写的，可能抄回网页内容，所以 `tel:`、`sms:`、
/// `intent:` 以及别的 App 的 deep link（包括支付）都不能直接拉起。
Uri? externalLinkTarget(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return null;
  return switch (uri.scheme.toLowerCase()) {
    'http' || 'https' when uri.host.isNotEmpty => uri,
    'mailto' => uri,
    _ => null,
  };
}

/// 本地 Markdown 链接指向的工作区路径；工作区链接永远不交给平台打开。
///
/// 相对路径按 [baseDir] 展开（会话 cwd / 当前 Markdown 文件目录）。查询
/// 串和 fragment 不是文件名；`file://` 只接受本机；其它 scheme、远端
/// authority、锚点和空目标都返回 null。
String? resolveWorkspaceLink(String url, {String? baseDir}) {
  var target = url.trim();
  final bracketed = target.startsWith('<') && target.endsWith('>');
  if (bracketed) target = target.substring(1, target.length - 1).trim();
  // `C:/A/b.png` 会被 Uri 解析成 scheme 为 `c` 的 URI（dsh-Go #1430）。
  if (_drive.hasMatch(target)) return _drivePath(target, cwd: baseDir);
  if (target.isEmpty ||
      target.startsWith('#') ||
      target.startsWith('?') ||
      target.startsWith('//')) {
    return null;
  }
  final uri = Uri.tryParse(target);
  if (uri == null) return null;
  if (uri.hasScheme) {
    if (uri.scheme.toLowerCase() != 'file' ||
        (uri.host.isNotEmpty && uri.host.toLowerCase() != 'localhost') ||
        uri.userInfo.isNotEmpty ||
        uri.hasPort) {
      return null;
    }
  } else if (uri.hasAuthority) {
    return null;
  }
  String path;
  try {
    path = Uri.decodeComponent(uri.path);
  } on FormatException {
    return null;
  } on ArgumentError {
    return null;
  }
  path = _withoutLineSuffix(path);
  // resolveSessionPath 也接受 file://；已经解过一次码的路径不能再交给它解码。
  if (path.isEmpty || _scheme.hasMatch(path)) return null;
  if (!path.startsWith('/') &&
      baseDir != null &&
      baseDir.isNotEmpty &&
      !baseDir.startsWith('/')) {
    return '$baseDir/$path';
  }
  return resolveSessionPath(path, cwd: baseDir);
}

/// 文件名，用于预览页标题；`a/b/c.dart` → `c.dart`。
String linkFileName(String path) {
  var normalized = path.replaceAll('\\', '/');
  while (normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  final cut = normalized.lastIndexOf('/');
  if (cut < 0) return normalized;
  final name = normalized.substring(cut + 1);
  return name.isEmpty ? normalized : name;
}

final _scheme = RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*:');
final _drive = RegExp(r'^[A-Za-z]:[\\/]');
final _hostLabel = RegExp(r'^[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?$');

/// Windows 盘符路径：`?` / `#` 不是 Windows 文件名的一部分。
String? _drivePath(String target, {String? cwd}) {
  final cut = target.indexOf(RegExp('[?#]'));
  if (cut >= 0) target = target.substring(0, cut);
  try {
    target = Uri.decodeFull(target);
  } on ArgumentError {
    // 保持写下来的样子。
  } on FormatException {
    return null;
  }
  target = _withoutLineSuffix(target);
  return resolveSessionPath(target, cwd: cwd);
}

/// 去掉模型常写的 `path:12` / `path:12:5` 行号后缀。
///
/// 回复里的源码引用通常是 `lib/a.dart:18`，而 Host 只认文件名。只剥
/// 末尾的纯数字段，`C:/A/a.dart` 的盘符不受影响；文件名本身真以
/// `:数字` 结尾的极端情况会被误判，判断依据是这段更像行号。
String _withoutLineSuffix(String path) {
  final match = RegExp(r'^(.*?)[:：](\d+)(?:[:：](\d+))?$').firstMatch(path);
  if (match == null) return path;
  final base = match.group(1)!;
  if (base.isEmpty || base.endsWith('/') || base.endsWith('\\')) return path;
  return base;
}

/// 扩展名看起来像文件、即使也是某个国家的域名。
const _fileEndings = {
  'md',
  'py',
  'rs',
  'sh',
  'pl',
  'pm',
  'so',
  'cc',
  'ps',
  'ml',
  'mk',
  'sv',
  'tf',
  'bz',
  'gz',
  'xz',
  'js',
  'ts',
  'go',
  'rb',
  'cs',
  'kt',
  'hs',
  'el',
  'ex',
  'fs',
  'jl',
  'db',
  'hh',
  'cp',
  'vb',
  'nb',
  'zip',
  'mov',
  'pro',
};

/// 三个字母以上、读作网站的域名后缀。
const _siteEndings = {
  'com',
  'net',
  'org',
  'edu',
  'gov',
  'mil',
  'int',
  'info',
  'biz',
  'dev',
  'app',
  'xyz',
  'top',
  'site',
  'online',
  'tech',
  'cloud',
  'page',
  'blog',
  'shop',
  'store',
  'art',
  'wiki',
  'news',
  'live',
  'life',
  'world',
  'today',
  'space',
  'website',
  'link',
  'club',
  'name',
  'mobi',
  'asia',
  'email',
  'studio',
  'design',
  'media',
  'network',
  'games',
  'chat',
  'fun',
  'icu',
  'vip',
  'ltd',
  'group',
  'global',
  'run',
  'codes',
  'tools',
  'software',
  'one',
  'plus',
  'social',
  'ink',
};
