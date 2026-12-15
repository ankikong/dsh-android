import 'dart:io';

import 'package:dsh_android/ui/files/download_open.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _channel = MethodChannel('dsh/files');

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('临时文件名', () {
    test('只保留最后一段并去掉控制字符', () {
      expect(tempFileName('a.pdf'), 'a.pdf');
      expect(tempFileName('dir/a.pdf'), 'a.pdf');
      expect(tempFileName(r'dir\a.bin'), 'a.bin');
      expect(tempFileName('a\u0000b.txt'), 'a_b.txt');
      expect(tempFileName(''), 'download');
      expect(tempFileName('..'), 'download');
      expect(tempFileName('/'), 'download');
    });
  });

  group('APK 识别', () {
    test('只按扩展名判断，大小写不敏感', () {
      expect(isApkName('dsh.apk'), isTrue);
      expect(isApkName('dir/DSH.APK'), isTrue);
      expect(isApkName('a.apks'), isFalse);
      expect(isApkName('a.apk.zip'), isFalse);
      expect(isApkName('apk'), isFalse);
    });
  });

  group('打开错误文案', () {
    test('没有能处理的应用', () {
      expect(
        openWithErrorText(PlatformException(code: 'no-app')),
        '手机上没有能打开这个文件的应用。',
      );
    });

    test('没有安装应用权限', () {
      expect(
        openWithErrorText(PlatformException(code: 'install-permission')),
        '没有安装应用的权限，请到设置里允许「安装未知应用」后再试。',
      );
    });

    test('找不到安装设置页', () {
      expect(
        openWithErrorText(PlatformException(code: 'no-settings')),
        '没有找到「安装未知应用」设置页，请到系统设置里手动允许。',
      );
    });

    test('临时文件不存在', () {
      expect(
        openWithErrorText(PlatformException(code: 'not-found')),
        '临时文件已不存在，请重试。',
      );
    });

    test('系统拒绝授权', () {
      expect(
        openWithErrorText(PlatformException(code: 'denied')),
        '系统拒绝了文件访问权限，请重试。',
      );
    });

    test('下载错误复用文件错误文案', () {
      expect(
        openWithErrorText(
          const DshRemoteException('workspace-file/not-found', 'missing'),
        ),
        '文件不存在或已被移动。',
      );
    });

    test('磁盘写入失败', () {
      expect(
        openWithErrorText(const FileSystemException('disk full')),
        '写入临时文件失败，检查存储空间后重试。',
      );
    });
  });

  group('保存到其他目录', () {
    late List<MethodCall> calls;
    late bool saved;

    setUp(() {
      calls = [];
      saved = true;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, (call) async {
            calls.add(call);
            return saved;
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(_channel, null);
    });

    test('把缓存路径和文件名交给原生保存', () async {
      final result = await saveFileToDirectory(
        file: File('/tmp/open/a.bin'),
        name: 'a.bin',
      );

      expect(result, isTrue);
      expect(calls, hasLength(1));
      expect(calls.single.method, 'saveFile');
      expect(calls.single.arguments, {
        'path': '/tmp/open/a.bin',
        'name': 'a.bin',
      });
    });

    test('用户在系统界面取消时返回 false', () async {
      saved = false;

      final result = await saveFileToDirectory(
        file: File('/tmp/open/a.bin'),
        name: 'a.bin',
      );

      expect(result, isFalse);
    });
  });

  group('保存错误文案', () {
    test('没有可用的保存界面', () {
      expect(
        saveFileErrorText(PlatformException(code: 'no-save')),
        '手机上没有可用的保存界面。',
      );
    });

    test('写入所选位置失败', () {
      expect(
        saveFileErrorText(PlatformException(code: 'save-failed')),
        '写入所选位置失败，检查存储空间后重试。',
      );
    });

    test('上一次保存还没结束', () {
      expect(
        saveFileErrorText(PlatformException(code: 'busy')),
        '上一次保存还没结束，请稍候再试。',
      );
    });

    test('临时文件不存在', () {
      expect(
        saveFileErrorText(PlatformException(code: 'not-found')),
        '临时文件已不存在，请重试。',
      );
    });

    test('平台不支持保存', () {
      expect(
        saveFileErrorText(MissingPluginException()),
        '当前平台不支持保存文件。',
      );
    });
  });
}
