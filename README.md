# 乡镇人口信息管理平台

离线 Win/Mac 桌面端人口信息管理软件，使用 Flutter Desktop、Dart、Riverpod、go_router 和 sqlite3mc/SQLite。

## 当前实现范围

- 本地 git 已初始化，规划文档已提交。
- Flutter 桌面应用骨架已创建。
- 路由守卫覆盖数据包选择、登录、修复、维护状态和业务页。
- 数据包生命周期 MVP 已接入真实文件目录：新建 `.populationpkg`、无密码识别 `package.json`、密码登录、数据库初始化、锁文件创建与释放。
- 人员与家庭 MVP 已接入 Application Service：人员新增/编辑/删除、身份证 HMAC 查重、家庭建户、可选户主、家庭成员唯一约束、户主唯一约束。
- 人员与家庭写入会在同一事务内写业务表、`change_events`、`audit_logs` 和 `batch_id`。
- 业务入口覆盖乡镇看板、单村看板、人员、家庭、年度、查询、批量、报表、附件、数据管理、审计、设置。
- 乡镇/单村看板已扩展人口画像：行政村、总人口、总户数、常住人口、年龄分段、教育、婚育、特殊群体、劳动力、医保社保和异常提醒。
- 看板公式指标已提供 `?` 帮助入口，展示计算公式和阶段划分依据。
- 人员录入、列表、详情、查询和报表已同步教育、在校、婚姻、劳动能力、技能、返乡创业、新型职业农民和特殊群体字段。
- 报表中心已支持模板管理，并内置教育劳动力台账、特殊群体帮扶台账等画像导出字段。
- 数据库 schema 覆盖人员、家庭、年度记录、标签、自定义字段、批量回滚、附件、导出、审计、变更事件、双 U盘同步冲突。
- `key_slots` 不放入加密主库，改由数据包非敏感 manifest/envelope 承载密钥解锁元信息，避免登录前无法解锁数据库的死循环。
- 管理员密码使用 PBKDF2-HMAC-SHA256 哈希保存；数据库密钥通过 manifest 中的 AES-GCM key envelope 解锁，不直接等于登录密码。

## 数据库说明

当前工程使用 `sqlite3` 直接初始化 schema，并通过 pubspec native hook 指定 `sqlite3mc`：

```yaml
hooks:
  user_defines:
    sqlite3:
      source: sqlite3mc
```

Drift DAO 仍是后续可选方向，但当前 `drift_dev/sqlparser` 组合在本机 Dart 3.10.9 / Flutter 3.38.10 下存在生成器编译缺陷，因此先以手写 SQL schema 保证项目可构建、可测试、可继续开发。

## 常用命令

```bash
PUB_HOSTED_URL=https://pub.flutter-io.cn FLUTTER_STORAGE_BASE_URL=https://storage.flutter-io.cn flutter pub get
flutter analyze
flutter test
```
