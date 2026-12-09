import 'package:dsh_android/state/agent_presets.dart';
import 'package:dsh_android/state/models.dart';
import 'package:dsh_client/dsh_client.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('内置模式的名称和说明由本地补齐，Host 名称优先', () {
    expect(agentPresetDisplayName('standard', null), '标准模式');
    expect(agentPresetDisplayName('ptc', null), 'PTC 模式');
    expect(
      agentPresetDisplayDescription(const AgentPresetInfo(id: 'cordis')),
      contains('插件'),
    );
    expect(
      agentPresetDisplayName(
        'review',
        const AgentPresetInfo(id: 'review', name: '代码审查'),
      ),
      '代码审查',
    );
    expect(
      agentPresetDisplayDescription(
        const AgentPresetInfo(id: 'review', description: '只看 diff'),
      ),
      '只看 diff',
    );
  });

  test('默认模式优先 isDefault，坏掉的默认值回退到第一个可用项', () {
    const presets = [
      AgentPresetInfo(id: 'broken', isDefault: true, broken: 'boom'),
      AgentPresetInfo(id: 'standard', name: '标准'),
      AgentPresetInfo(id: 'ptc', isDefault: true),
    ];
    expect(defaultAgentPresetId(presets), 'ptc');
    expect(
      defaultAgentPresetId(const [
        AgentPresetInfo(id: 'broken', isDefault: true, broken: 'boom'),
        AgentPresetInfo(id: 'standard'),
      ]),
      'standard',
    );
    expect(defaultAgentPresetId(const []), isNull);
  });

  test('会话已记录的模式优先于 Host 默认值', () {
    const presets = [
      AgentPresetInfo(id: 'standard', isDefault: true),
      AgentPresetInfo(id: 'ptc'),
    ];
    expect(
      effectiveAgentPresetId(sessionPreset: 'ptc', presets: presets),
      'ptc',
    );
    expect(
      effectiveAgentPresetId(sessionPreset: null, presets: presets),
      'standard',
    );
    expect(effectiveAgentPresetId(sessionPreset: null, presets: null), isNull);
  });

  test('生效模型按本会话选择、投影、主机默认回退', () {
    const live = ModelSelection(provider: 'p', model: 'live');
    const projected = ModelSelection(provider: 'p', model: 'projected');
    const defaults = ModelSelection(provider: 'p', model: 'default');
    final projections = SessionProjections(3, {
      'modelSelection': {'next': projected.toJson()},
    });

    expect(
      effectiveModelSelection(
        live: live,
        projections: projections,
        hostDefault: defaults,
      )?.model,
      'live',
    );
    expect(
      effectiveModelSelection(
        projections: projections,
        hostDefault: defaults,
      )?.model,
      'projected',
    );
    expect(
      effectiveModelSelection(
        projections: SessionProjections.empty,
        hostDefault: defaults,
      )?.model,
      'default',
    );
    expect(effectiveModelSelection(), isNull);
  });
}
