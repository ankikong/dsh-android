import 'package:dsh_android/state/files.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('Markdown 预览判断', () {
    test('按扩展名识别 .md / .markdown，大小写不敏感', () {
      expect(isMarkdownPath('docs/notes.md'), isTrue);
      expect(isMarkdownPath('README.MARKDOWN'), isTrue);
      expect(isMarkdownPath(r'C:\docs\notes.md'), isTrue);
    });

    test('其他文件不按 Markdown 渲染', () {
      expect(isMarkdownPath('docs/notes.txt'), isFalse);
      expect(isMarkdownPath('docs/md'), isFalse);
      expect(isMarkdownPath('docs/notes.md.bak'), isFalse);
      expect(isMarkdownPath(''), isFalse);
    });
  });

  group('文件预览错误文案', () {
    test('工作区错误码给中文下一步', () {
      expect(
        filePreviewErrorText(
          const DshRemoteException('workspace-file/not-found', 'missing'),
        ),
        '文件不存在或已被移动。',
      );
      expect(
        filePreviewErrorText(
          const DshRemoteException('workspace-file/not-allowed', 'denied'),
        ),
        '主机不允许读取这个文件。',
      );
      expect(
        filePreviewErrorText(
          const DshRemoteException('workspace-file/not-regular-file', 'dir'),
        ),
        '这是一个文件夹，不是文件。',
      );
    });

    test('未连接主机时说清楚', () {
      expect(filePreviewErrorText(StateError('未连接主机')), '未连接主机，连接后重试。');
    });

    test('未知错误保留原始信息', () {
      expect(
        filePreviewErrorText(
          const DshRemoteException('workspace-file/weird', 'boom'),
        ),
        '读取失败：boom',
      );
    });
  });

  group('文件下载错误文案', () {
    test('工作区错误码给中文下一步', () {
      expect(
        fileDownloadErrorText(
          const DshRemoteException('workspace-file/not-found', 'missing'),
        ),
        '文件不存在或已被移动。',
      );
      expect(
        fileDownloadErrorText(
          const DshRemoteException('workspace-file/not-allowed', 'denied'),
        ),
        '主机不允许读取这个文件。',
      );
      expect(
        fileDownloadErrorText(
          const DshRemoteException('workspace-file/changed', 'changed'),
        ),
        '文件在下载过程中被修改，请重试。',
      );
    });

    test('未知错误保留原始信息', () {
      expect(
        fileDownloadErrorText(
          const DshRemoteException('workspace-file/weird', 'boom'),
        ),
        '下载失败：boom',
      );
      expect(fileDownloadErrorText(StateError('未连接主机')), '未连接主机，连接后重试。');
    });
  });
}
