import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../client/web_host.dart';
import '../../state/hosts.dart';
import '../theme/theme.dart';

typedef HostSubmit = Future<void> Function(HostSubmission submission);

class HostSubmission {
  const HostSubmission({
    required this.baseUri,
    required this.address,
    this.token,
    this.name,
    this.headers = const {},
  });

  final Uri baseUri;
  final String address;
  final String? token;
  final String? name;
  final Map<String, String> headers;
}

/// 地址 + token 表单，欢迎页与「修改主机」共用。
class HostForm extends ConsumerStatefulWidget {
  const HostForm({
    super.key,
    this.initialAddress,
    this.initialName,
    this.hostId,
    this.tokenRequired = false,
    this.submitLabel = '连接',
    required this.onSubmit,
  });

  final String? initialAddress;
  final String? initialName;

  /// Editing an existing host: load its custom headers from secure storage.
  final String? hostId;
  final bool tokenRequired;
  final String submitLabel;
  final HostSubmit onSubmit;

  @override
  ConsumerState<HostForm> createState() => _HostFormState();
}

class _HostFormState extends ConsumerState<HostForm> {
  late final TextEditingController _address = TextEditingController(
    text: widget.initialAddress ?? '',
  );
  late final TextEditingController _name = TextEditingController(
    text: widget.initialName ?? '',
  );
  final _token = TextEditingController();
  final _addressFocus = FocusNode();
  final _tokenFocus = FocusNode();
  bool _obscure = true;
  bool _busy = false;
  String? _error;
  final _headers = <_HeaderRow>[];

  @override
  void initState() {
    super.initState();
    if (widget.hostId != null) _loadHeaders(widget.hostId!);
  }

  Future<void> _loadHeaders(String hostId) async {
    final stored = await ref.read(hostStoreProvider).readHeaders(hostId);
    if (!mounted) return;
    setState(() {
      _headers
        ..clear()
        ..addAll([
          for (final entry in stored.entries)
            _HeaderRow(name: entry.key, value: entry.value),
        ]);
    });
  }

  Map<String, String> _parseHeaders() {
    final headers = <String, String>{};
    final seen = <String>{};
    final reserved = {
      'host',
      'cookie',
      'content-length',
      'connection',
      'transfer-encoding',
    };
    for (final row in _headers) {
      final name = row.name.text.trim();
      final value = row.value.text.trim();
      if (name.isEmpty && value.isEmpty) continue;
      if (name.isEmpty) throw const HostInputError('Header 名称不能为空。');
      if (!RegExp(r"^[!#$%&'*+\-.^_`|~0-9A-Za-z]+$").hasMatch(name)) {
        throw HostInputError('Header 名称不合法：$name');
      }
      if (reserved.contains(name.toLowerCase())) {
        throw HostInputError('$name 由连接层管理，不能自定义。');
      }
      if (value.contains('\r') || value.contains('\n')) {
        throw HostInputError('$name 的值不能包含换行。');
      }
      if (!seen.add(name.toLowerCase())) {
        throw HostInputError('Header 重复：$name');
      }
      headers[name] = value;
    }
    return headers;
  }

  @override
  void dispose() {
    _address.dispose();
    _name.dispose();
    _token.dispose();
    _addressFocus.dispose();
    _tokenFocus.dispose();
    for (final row in _headers) {
      row.dispose();
    }
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) return;
    final parsed = WebHost.parseAddress(text);
    if (parsed == null) {
      setState(() => _error = '剪贴板里没有可识别的 dsh web 地址。');
      return;
    }
    setState(() {
      _address.text = parsed.base.toString();
      if (parsed.token != null) _token.text = parsed.token!;
      _error = null;
    });
  }

  Future<void> _submit() async {
    if (_busy) return;
    final address = _address.text.trim();
    final tokenText = _token.text.trim();
    try {
      final parsed = HostInput.parse(
        address: address,
        token: tokenText.isEmpty ? null : tokenText,
      );
      final headers = _parseHeaders();
      setState(() {
        _busy = true;
        _error = null;
      });
      await widget.onSubmit(
        HostSubmission(
          baseUri: parsed.baseUri,
          address: parsed.baseUri.toString(),
          token: parsed.token,
          name: _name.text.trim().isEmpty ? null : _name.text.trim(),
          headers: headers,
        ),
      );
    } on HostInputError catch (e) {
      if (!mounted) return;
      setState(() => _error = e.message);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '保存失败：$e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = DshColors.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('远程主机', style: AppType.eyebrow(color: colors.textTertiary)),
        const SizedBox(height: 10),
        Text('连接你的 DSH', style: text.headlineMedium),
        const SizedBox(height: 8),
        Text(
          '填写 dsh web 的地址和启动 token。只连接远程主机，本机不运行引擎。',
          style: text.bodySmall?.copyWith(
            color: colors.textTertiary,
            height: 1.5,
          ),
        ),
        const SizedBox(height: 22),
        _FieldLabel('名称（可选）'),
        const SizedBox(height: 8),
        TextField(
          controller: _name,
          enabled: !_busy,
          textInputAction: TextInputAction.next,
          decoration: const InputDecoration(hintText: '例如：家里的 Mac'),
          onSubmitted: (_) => _addressFocus.requestFocus(),
        ),
        const SizedBox(height: 16),
        _FieldLabel('地址'),
        const SizedBox(height: 8),
        TextField(
          controller: _address,
          focusNode: _addressFocus,
          enabled: !_busy,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.next,
          autocorrect: false,
          enableSuggestions: false,
          decoration: InputDecoration(
            hintText: 'https://dsh.example.com',
            prefixIcon: Icon(AppIcons.browser, size: 20),
            suffixIcon: IconButton(
              tooltip: '粘贴启动地址',
              onPressed: _busy ? null : _paste,
              icon: Icon(AppIcons.copy, size: 20),
            ),
          ),
          onSubmitted: (_) => _tokenFocus.requestFocus(),
        ),
        const SizedBox(height: 16),
        _FieldLabel('启动 token（可留空）'),
        const SizedBox(height: 8),
        TextField(
          controller: _token,
          focusNode: _tokenFocus,
          enabled: !_busy,
          obscureText: _obscure,
          autocorrect: false,
          enableSuggestions: false,
          keyboardType: TextInputType.visiblePassword,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            hintText: 'dsh web 启动时打印的 token',
            prefixIcon: Icon(AppIcons.apiKey, size: 20),
            suffixIcon: IconButton(
              tooltip: _obscure ? '显示 token' : '隐藏 token',
              onPressed: () => setState(() => _obscure = !_obscure),
              icon: Icon(
                _obscure ? AppIcons.showSecret : AppIcons.hideSecret,
                size: 20,
              ),
            ),
          ),
          onSubmitted: (_) => _submit(),
        ),
        const SizedBox(height: 18),
        _FieldLabel('自定义 HTTP Headers（可选）'),
        const SizedBox(height: 6),
        Text(
          '值保存在安全存储；Host/Cookie/Content-Length 等连接头不可覆盖。',
          style: text.labelSmall?.copyWith(
            color: colors.textTertiary,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 8),
        for (final row in _headers)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: TextField(
                    controller: row.name,
                    enabled: !_busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      hintText: 'Header 名称',
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  flex: 5,
                  child: TextField(
                    controller: row.value,
                    enabled: !_busy,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: const InputDecoration(
                      hintText: '值',
                      isDense: true,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: '删除 Header',
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                          _headers.remove(row);
                          row.dispose();
                        }),
                  icon: const Icon(AppIcons.remove, size: 18),
                ),
              ],
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: _busy
                ? null
                : () => setState(() => _headers.add(_HeaderRow())),
            icon: const Icon(AppIcons.add, size: 18),
            label: const Text('添加 Header'),
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(AppIcons.warning, size: 16, color: colors.danger),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  _error!,
                  style: text.bodySmall?.copyWith(color: colors.danger),
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 22),
        FilledButton(
          onPressed: _busy ? null : _submit,
          child: _busy
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(widget.submitLabel),
        ),
        const SizedBox(height: 14),
        Text(
          '主机需以 --trusted-host <域名> 启动 dsh web；HTTP 仅建议在内网/反向代理后使用。',
          style: text.labelSmall?.copyWith(
            color: colors.textDisabled,
            height: 1.5,
          ),
        ),
      ],
    );
  }
}

class _HeaderRow {
  _HeaderRow({String name = '', String value = ''})
    : name = TextEditingController(text: name),
      value = TextEditingController(text: value);

  final TextEditingController name;
  final TextEditingController value;

  void dispose() {
    name.dispose();
    value.dispose();
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Text(
    text,
    style: Theme.of(context).textTheme.labelMedium?.copyWith(
      color: DshColors.of(context).textTertiary,
      letterSpacing: 0.2,
    ),
  );
}
