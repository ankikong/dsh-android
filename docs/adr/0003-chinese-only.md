# ADR-0003: 中文单语，不做 i18n

- 状态：接受
- 日期：2026-12-07
- 关联：全部 UI

## 决定

产品文案、错误、日期格式固定中文；不引入 ARB、gen-l10n、语言切换或 locale provider。
保留 `flutter_localizations` 只为 Material 组件提供中文文案，`supportedLocales` 固定 `zh_CN`。

## 后果

- 正面：少一层生成/校验，文案就在使用处，移植 dsh-Go 时只取中文。
- 负面：未来要国际化需要全量抽取文案；届时用 ADR 重新评估。

