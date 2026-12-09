import 'dart:io';

import 'package:dsh_android/ui/files/download_open.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  late DownloadCache cache;
  const session = 'session-1';
  const path = '/workspace/build/app.apk';
  const name = 'app.apk';

  setUp(() async {
    root = await Directory.systemTemp.createTemp('dsh-download-cache-');
    cache = DownloadCache(root);
  });

  tearDown(() async {
    if (await root.exists()) await root.delete(recursive: true);
  });

  Future<File> download(String version) async {
    final file = await cache.begin(
      sessionId: session,
      path: path,
      name: name,
      version: version,
    );
    await file.writeAsBytes([1, 2, 3, 4]);
    await cache.finish(
      file: file,
      sessionId: session,
      path: path,
      name: name,
      version: version,
      bytes: 4,
    );
    return file;
  }

  test('同一路径与版本复用，版本/文件名变化不复用', () async {
    expect(
      await cache.find(
        sessionId: session,
        path: path,
        name: name,
        version: 'v1',
      ),
      isNull,
    );

    final file = await download('v1');
    final reused = await cache.find(
      sessionId: session,
      path: path,
      name: name,
      version: 'v1',
    );
    expect(reused?.path, file.path);

    expect(
      await cache.find(
        sessionId: session,
        path: path,
        name: name,
        version: 'v2',
      ),
      isNull,
    );
    expect(
      await cache.find(
        sessionId: session,
        path: path,
        name: 'renamed.apk',
        version: 'v1',
      ),
      isNull,
    );
    expect(
      await cache.find(
        sessionId: 'session-2',
        path: path,
        name: name,
        version: 'v1',
      ),
      isNull,
    );
  });

  test('没有版本时不复用，避免旧文件冒充新内容', () async {
    final file = await download('');
    expect(await file.exists(), isTrue);
    expect(
      await cache.find(sessionId: session, path: path, name: name, version: ''),
      isNull,
    );
  });

  test('元数据缺失或损坏、文件缺失都不复用', () async {
    final file = await download('v1');
    final meta = File('${file.parent.path}/meta.json');

    await meta.writeAsString('not json');
    expect(
      await cache.find(
        sessionId: session,
        path: path,
        name: name,
        version: 'v1',
      ),
      isNull,
    );

    await cache.finish(
      file: file,
      sessionId: session,
      path: path,
      name: name,
      version: 'v1',
      bytes: 4,
    );
    await file.delete();
    expect(
      await cache.find(
        sessionId: session,
        path: path,
        name: name,
        version: 'v1',
      ),
      isNull,
    );
  });

  test('同一版本重新开始时只清掉这一版本目录', () async {
    final old = await download('v1');
    final other = await download('v2');
    final again = await cache.begin(
      sessionId: session,
      path: path,
      name: name,
      version: 'v1',
    );
    expect(again.parent.path, old.parent.path);
    expect(await old.exists(), isFalse);
    expect(await other.exists(), isTrue);
  });
}
