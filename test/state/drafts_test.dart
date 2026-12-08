import 'package:dsh_android/state/drafts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('按主机 + 会话读写草稿', () async {
    final prefs = await SharedPreferences.getInstance();
    final store = DraftStore(prefs);
    await store.write('web-1', 's-1', 'draft text');
    expect(store.read('web-1', 's-1'), 'draft text');
    expect(store.read('web-2', 's-1'), isNull);
    expect(store.read('web-1', 's-2'), isNull);
    await store.write('web-1', 's-1', '   ');
    expect(store.read('web-1', 's-1'), isNull);
  });
}
