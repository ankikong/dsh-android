import 'package:dsh_android/state/commands.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('slashToken 只匹配首行无参数指令', () {
    expect(slashToken('/comp'), 'comp');
    expect(slashToken('  /model'), 'model');
    expect(slashToken('/permission danger'), isNull);
    expect(slashToken('hello /model'), isNull);
    expect(slashToken('/model\nmore'), isNull);
  });

  test('filterSlashCommands 前缀优先，支持中文别名', () {
    final matches = filterSlashCommands(builtinSlashCommands, 'co');
    expect(matches.map((c) => c.name), ['compact']);
    expect(filterSlashCommands(builtinSlashCommands, '压缩').map((c) => c.name), [
      'compact',
    ]);
    expect(
      filterSlashCommands(builtinSlashCommands, '').length,
      builtinSlashCommands.length,
    );
  });

  test('resolveSlashCommand 接受名字与中文别名', () {
    expect(resolveSlashCommand(builtinSlashCommands, 'plan'), 'plan');
    expect(resolveSlashCommand(builtinSlashCommands, '计划'), 'plan');
    expect(resolveSlashCommand(builtinSlashCommands, 'nope'), isNull);
  });
}
