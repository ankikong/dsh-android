import 'package:dsh_android/ui/chat/markdown_links.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const cwd = '/root/workspace';

  group('工作区链接解析', () {
    final cases = <String, String>{
      'out/Q3%20report.docx': '$cwd/out/Q3 report.docx',
      '<out/Q3%20report.docx>': '$cwd/out/Q3 report.docx',
      'out/report%23v1.docx#page2': '$cwd/out/report#v1.docx',
      '<out/report%23v1.docx#page2>': '$cwd/out/report#v1.docx',
      'out/report%3Fv1.docx?download=1': '$cwd/out/report?v1.docx',
      'out/100%25.docx': '$cwd/out/100%.docx',
      'out/a%2520b.docx': '$cwd/out/a%20b.docx',
      '<out/a%2520b.docx>': '$cwd/out/a%20b.docx',
      'file:///root/report%23v1.docx': '/root/report#v1.docx',
      'file://localhost/root/a%20b.docx': '/root/a b.docx',
      '<file://localhost/root/a%2520b.docx>': '/root/a%20b.docx',
      'out/%E6%96%87%E6%A1%A3.docx': '$cwd/out/文档.docx',
      '../report.docx': '/root/report.docx',
      '<out/word report.docx>': '$cwd/out/word report.docx',
      // Windows Host：和 dsh-Go 的产物卡一样按盘符路径读。
      'C:/A/probe.png': 'C:/A/probe.png',
      'C:/A/my%20shot.png': 'C:/A/my shot.png',
      'C:/A/report.pdf?download=1#page2': 'C:/A/report.pdf',
      '<C:/A/my%20shot.png>': 'C:/A/my shot.png',
      r'C:\work\report.docx': r'C:\work\report.docx',
      // 模型常写 `path:line` / `path:line:col`，Host 只认文件名。
      'lib/ui/chat/markdown_link_actions.dart:18':
          '$cwd/lib/ui/chat/markdown_link_actions.dart',
      'lib/ui/chat/markdown_link_actions.dart:18:5':
          '$cwd/lib/ui/chat/markdown_link_actions.dart',
      'lib/ui/chat/markdown_link_actions.dart：18':
          '$cwd/lib/ui/chat/markdown_link_actions.dart',
      'C:/A/report.pdf:12': 'C:/A/report.pdf',
      // 以数字结尾但不是行号的文件名保持原样。
      'out/2024': '$cwd/out/2024',
    };

    for (final MapEntry(key: target, value: expected) in cases.entries) {
      test('$target → $expected', () {
        expect(resolveWorkspaceLink(target, baseDir: cwd), expected);
      });
    }

    for (final target in [
      '',
      ' ',
      '#section',
      '?download=1',
      '//example.com/file.docx',
      'file://example.com/file.docx',
      'file://user@localhost/file.docx',
      'file://localhost:80/file.docx',
      'https://example.com/file.docx',
      'javascript:alert(1)',
      'file%3A%2F%2F%252Froot',
      'bad%FFname.docx',
    ]) {
      test('非本地链接不变成文件：$target', () {
        expect(resolveWorkspaceLink(target, baseDir: cwd), isNull);
      });
    }

    test('相对 cwd 原样保留', () {
      expect(
        resolveWorkspaceLink('report.docx', baseDir: 'output'),
        'output/report.docx',
      );
    });

    test('工作目录未知时保留相对路径，交给 Host 解析', () {
      expect(resolveWorkspaceLink('notes.md'), 'notes.md');
    });
  });

  group('裸域名', () {
    test('网站补成 https', () {
      final cases = {
        'example.com': 'https://example.com',
        'www.example.com/docs?a=1#top': 'https://www.example.com/docs?a=1#top',
        'docs.python.org/3/library/os.html':
            'https://docs.python.org/3/library/os.html',
        'github.io': 'https://github.io',
        'deepseek.cn': 'https://deepseek.cn',
        '<example.org>': 'https://example.org',
      };
      for (final MapEntry(key: target, value: site) in cases.entries) {
        expect(bareDomainLink(target), Uri.parse(site), reason: target);
      }
    });

    test('文件名、路径和带 scheme 的目标不是网站', () {
      for (final target in [
        'notes.md',
        'main.py',
        'lib.rs',
        'build.sh',
        'app.js',
        'index.ts',
        'archive.zip',
        'clip.mov',
        'next.config',
        'README',
        'src/app.js',
        './example.com',
        '/root/example.com',
        '../example.com',
        'lesson01-demo.js',
        'v1.0',
        '1.2.3',
        'https://example.com',
        'file:///root/a.com',
        'mailto:a@example.com',
        '//example.com',
        'exa mple.com',
        '笔记.com',
        '',
      ]) {
        expect(bareDomainLink(target), isNull, reason: target);
      }
    });
  });

  group('外链白名单', () {
    test('只放行 http / https / mailto', () {
      for (final target in [
        'https://example.com/a',
        'http://example.com/a',
        'mailto:a@example.com',
      ]) {
        expect(externalLinkTarget(target), Uri.parse(target), reason: target);
      }
      for (final target in [
        'lesson.js',
        'file:///root/a.js',
        'intent://open',
        'javascript:alert(1)',
        'tel:123',
        'https://',
      ]) {
        expect(externalLinkTarget(target), isNull, reason: target);
      }
    });
  });

  group('链接分类', () {
    test('工作区文件', () {
      final target = classifyMarkdownLink('notes.md', baseDir: cwd);
      expect(target, isA<MarkdownFileTarget>());
      target as MarkdownFileTarget;
      expect(target.path, '$cwd/notes.md');
      expect(target.site, isNull);
    });

    test('裸域名同时保留文件与网址两条路', () {
      final target = classifyMarkdownLink('example.com', baseDir: cwd);
      expect(target, isA<MarkdownFileTarget>());
      target as MarkdownFileTarget;
      expect(target.path, '$cwd/example.com');
      expect(target.site, Uri.parse('https://example.com'));
    });

    test('明确的外链不落到文件预览', () {
      final target = classifyMarkdownLink('https://example.com/a.md');
      expect(target, isA<MarkdownWebTarget>());
      expect(
        (target as MarkdownWebTarget).uri,
        Uri.parse('https://example.com/a.md'),
      );
    });

    test('锚点和未知 scheme 不打开', () {
      for (final target in ['#section', 'javascript:alert(1)', 'intent://x']) {
        expect(
          classifyMarkdownLink(target, baseDir: cwd),
          isA<MarkdownIgnoredTarget>(),
          reason: target,
        );
      }
    });
  });

  test('预览页标题取文件名', () {
    expect(linkFileName('/root/work/notes.md'), 'notes.md');
    expect(linkFileName(r'C:\work\notes.md'), 'notes.md');
    expect(linkFileName('notes.md'), 'notes.md');
    expect(linkFileName('out/'), 'out');
  });
}
