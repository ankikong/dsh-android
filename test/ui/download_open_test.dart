import 'dart:io';

import 'package:dsh_android/ui/files/download_open.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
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
}
