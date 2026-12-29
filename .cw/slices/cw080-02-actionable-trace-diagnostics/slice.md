# 02: 追溯图校验可执行报错指引

**Spec:** cw080-discovery-specification

**Blocked by:** None (can start immediately)

**User Stories:** #3

**Risk Hint:** Low - 纯校验提示增强，无状态机或契约风险

**Status:** ready-for-design

**What to build:** 增强构建收尾阶段的追溯图校验报错，当图拓扑、边方向或符号关联不满足规则时，直接输出清晰、可执行的修复指引，让代理无需翻阅校验源码或反复试错即可一次性修好。

- [ ] 追溯图存在边方向错误或缺失关联时，校验报错明确指出具体问题节点与可直接执行的修复方式
- [ ] 合法的追溯图校验行为与通过结果保持不变
