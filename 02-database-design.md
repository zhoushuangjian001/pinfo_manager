# 乡镇人口信息管理平台数据库设计

版本：v1.0  
日期：2026-07-20  
适用客户端：Flutter Desktop / Dart / sqlite3mc / SQLite
数据库目标：安全、可扩展、查询快、支持年度历史、审计追溯和双U盘同步

## 1. 数据库选型结论

推荐方案：

| 项目 | 推荐 |
|---|---|
| 主数据库 | SQLite |
| Dart 访问层 | 当前使用 sqlite3 直接访问，预留 Drift DAO |
| 加密方案 | SQLCipher 或经 POC 验证的 SQLite 加密动态库 |
| ID 规则 | UUID/ULID，禁止自增 ID |
| 附件 | 独立加密附件库，数据库只存元信息 |
| 同步 | change_events + sync_state + per_replica_cursor + sync_conflicts |
| 迁移 | 手写 SQL migration + 数据包 schema_version |

选择理由：

| 要求 | 说明 |
|---|---|
| 离线桌面端 | SQLite 适合本地单机数据库 |
| 数据规模 | 1-10 万人口、多年记录、合理索引后查询压力可控 |
| 关系复杂 | 人员、家庭、亲属、年度记录适合关系型数据库 |
| 报表统计 | SQL 更适合多条件筛选和聚合统计 |
| 双副本同步 | 关系表 + 变更日志便于判断冲突 |
| 安全 | SQLCipher 可提供数据库级加密 |
| Dart 集成 | 当前以 sqlite3 直接访问保证可构建；Drift DAO 在生成器兼容性 POC 通过后接入 |

不建议作为主库：

| 方案 | 原因 |
|---|---|
| Excel / CSV | 无法支撑权限、审计、同步、历史、附件和关系约束 |
| JSON 文件 | 复杂查询、并发恢复、部分更新、统计性能都不合适 |
| Hive / SharedPreferences | 更适合轻量键值数据，不适合复杂关系和报表 |
| 普通未加密 SQLite | U盘被复制后数据可直接读取，不满足安全要求 |
| 商业付费数据库/加密扩展 | 本项目内部使用且不采购付费签名/授权，应优先避免 |

必须先做 POC：

| POC 项 | 验证内容 |
|---|---|
| 加密库 | Windows/macOS 上能否稳定加载 SQLCipher/加密 SQLite 动态库 |
| sqlite3mc 集成 | 加密数据库打开、迁移、事务、复杂查询 |
| U盘读写 | 误拔、空间不足、写入中断、恢复 |
| 备份恢复 | 加密备份、完整性校验、恢复后打开 |
| 同步中断 | A 写入成功、B 写入失败后的恢复 |

## 2. 写入模式决策

数据库可以直接写 U盘，也可以使用本地加密工作副本。首版必须通过 POC 后再确定，不能默认直接写 U盘。

| 模式 | 数据位置 | 优点 | 风险 | 适用条件 |
|---|---|---|---|---|
| 直接写 U盘 | U盘加密数据库 | 流程简单，数据始终在 U盘 | U盘慢、误拔、空间不足时更容易损坏 | POC 证明稳定，且写入量可控 |
| 本地加密工作副本 | 本机临时加密副本，关闭或保存时原子提交回 U盘 | 性能和恢复更好 | 实现复杂，需要严格清理本机残留 | 推荐优先评估 |

本地加密工作副本规则：

| 规则 | 说明 |
|---|---|
| 本地不落明文 | 本地工作库和附件缓存仍必须加密 |
| 打开时校验 | 从 U盘复制前先校验 manifest |
| 提交时原子替换 | 先写临时数据包，校验通过后替换正式数据包 |
| pending commit | 提交中断时留下恢复标记，下次打开继续提交或回滚 |
| 关闭时清理 | 删除本地工作副本和临时解密文件 |

## 3. 数据包文件结构

U盘中的数据包建议采用目录结构，而不是散落文件。

```text
TownshipPopulationPackage/
  package.json                 # 非敏感元信息
  package.manifest             # 文件清单和完整性摘要
  database/
    main.db                    # SQLCipher 加密数据库
    main.db-journal            # rollback journal，正常关闭后不应残留
  attachments/
    2026/
      encrypted_attachment_files
  backups/
    rollback/
    external_index/
  sync/
    exchange/
    receipts/
  locks/
    package.lock
  reports/
    templates/
```

说明：

| 文件 | 说明 |
|---|---|
| package.json | 只保存非敏感信息，例如乡镇名、数据包编号、版本 |
| package.manifest | 记录数据库、附件、模板、备份索引的摘要 |
| main.db | 加密数据库，不能明文打开 |
| attachments | 加密附件文件，不存明文 |
| backups | 本盘回滚备份和外部灾备索引 |
| sync | 加密同步中转包、同步回执 |
| locks | 锁文件、心跳、异常恢复信息 |

## 4. SQLite 运行参数建议

U盘场景优先保证安全和恢复能力。

| 参数 | 建议 |
|---|---|
| foreign_keys | ON |
| journal_mode | DELETE 或 TRUNCATE，优先不默认 WAL |
| synchronous | FULL |
| busy_timeout | 设置合理等待时间，例如 5000ms |
| temp_store | MEMORY，减少临时文件落盘 |
| secure_delete | ON 或按性能评估开启 |
| wal | 默认不启用；如未来启用，必须确保 `-wal`/`-shm` 文件随数据包完整管理 |

WAL 注意事项：

| 问题 | 说明 |
|---|---|
| 文件完整性 | WAL 会产生额外文件，复制或迁移时容易遗漏 |
| 跨电脑移动 | 未 checkpoint 的 WAL 可能导致另一台电脑看到旧数据或打不开 |
| U盘误拔 | 多文件状态更复杂 |
| 推荐 | 首版优先使用 rollback journal + FULL synchronous |

## 5. ID、时间和状态规则

| 项目 | 规则 |
|---|---|
| 主键 | 所有核心对象使用 UUID/ULID 字符串 |
| 禁止 | 禁止用数据库自增 ID 作为同步对象 ID |
| 时间 | 保存 UTC 时间戳，同时页面按本地时区显示 |
| 业务日期 | 死亡日期、缴费日期、迁出日期等保存为日期字段 |
| 软删除 | 核心数据不物理删除，使用 status、effective_to、deleted_at |
| 版本 | 核心表带 object_version，用于同步和冲突判断 |
| 批次 | 批量操作写 batch_id |
| 来源 | source 标记人工录入、读卡器、批量导入、同步、年度结转 |

通用字段：

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | UUID/ULID |
| status | text | active、archived、voided、disabled 等 |
| created_at | integer | UTC 时间戳 |
| created_by | text | 用户 ID |
| updated_at | integer | UTC 时间戳 |
| updated_by | text | 用户 ID |
| effective_from | integer | 生效时间 |
| effective_to | integer nullable | 失效时间 |
| object_version | integer | 对象版本号 |
| source | text | 数据来源 |
| batch_id | text nullable | 批量操作 ID |
| remark | text nullable | 备注 |

## 6. 表分组

| 分组 | 表 |
|---|---|
| 数据包 | package_meta、replicas、schema_migrations |
| 账号权限 | users、roles、permissions、user_role_links、trusted_time_logs |
| 行政区划 | towns、villages；village_groups 仅保留旧数据包兼容 |
| 人员 | persons、person_status_events、population_events、person_contacts、identity_read_logs、custom_field_definitions、custom_field_values |
| 家庭关系 | households、household_memberships、kinship_relations、guardianships |
| 年度业务 | annual_snapshots、medical_records、social_security_records、welfare_records、employment_records、military_records |
| 标签 | tags、tag_assignments、tag_merge_logs |
| 附件 | attachments、attachment_links |
| 查询报表 | saved_queries、report_templates、report_template_fields、export_logs |
| 批量回滚 | batch_operations、rollback_points、rollback_items |
| 审计同步 | audit_logs、change_events、sync_states、sync_sessions、sync_conflicts |

## 7. 数据包和副本表

### package_meta

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 数据包 ID |
| data_family_id | text | 数据族 ID，同源副本相同 |
| package_name | text | 数据包名称 |
| town_name | text | 乡镇名称 |
| schema_version | integer | 数据库结构版本 |
| app_min_version | text | 最低兼容软件版本 |
| encryption_key_id | text | 当前数据库密钥标识 |
| created_at | integer | 创建时间 |
| last_opened_at | integer | 最近打开时间 |
| last_trusted_time | integer | 最近可信操作时间 |

### replicas

| 字段 | 类型 | 说明 |
|---|---|---|
| replica_id | text | 当前副本 ID |
| data_family_id | text | 数据族 ID |
| media_fingerprint | text | U盘介质指纹 |
| created_from_replica_id | text nullable | 来源副本 |
| base_snapshot_id | text nullable | 创建副本时的基础快照 |
| created_at | integer | 创建时间 |
| last_write_at | integer | 最近写入 |
| status | text | active、readonly、retired |

规则：

| 场景 | 规则 |
|---|---|
| 正规创建同步副本 | 分配新的 replica_id |
| 手工复制到新 U盘 | 检测 media_fingerprint 变化，写入前必须注册新副本 |
| 未注册副本 | 只能只读打开 |
| replica_id 相同且双方都修改 | 禁止自动同步 |

## 8. 账号权限表

### users

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 用户 ID |
| username | text | 登录名 |
| display_name | text | 显示名 |
| password_hash | blob | 密码哈希 |
| password_salt | blob | 盐 |
| password_kdf_params_json | text | 密码 KDF 参数，包含算法、迭代次数和位数 |
| account_type | text | admin、temporary |
| valid_from | integer nullable | 临时账号开始时间 |
| valid_to | integer nullable | 临时账号结束时间 |
| allowed_village_ids | text nullable | 授权村范围，JSON |
| field_policy | text nullable | 字段权限，JSON |
| status | text | active、disabled、expired |

密钥槽位置：

| 项目 | 规则 |
|---|---|
| key slot/envelope | 放在数据包 `package.json`，不放入加密主库 |
| 数据库密钥 | 由登录密码派生的包装密钥解开，不直接等于登录密码 |
| 登录校验 | 先通过 envelope 解出数据库密钥并打开数据库，再校验 users.password_hash |

### trusted_time_logs

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 日志 ID |
| observed_time | integer | 当前系统时间 |
| last_trusted_time | integer | 数据包记录的最近可信时间 |
| result | text | ok、backward、admin_confirmed |
| user_id | text nullable | 用户 |
| created_at | integer | 记录时间 |

规则：

| 场景 | 规则 |
|---|---|
| 时间倒退 | 禁止临时账号登录或要求管理员确认 |
| 管理员确认 | 写入 trusted_time_logs |
| 数据包关闭 | 更新 last_trusted_time |

## 9. 行政区划表

### towns / villages

行政村是最小业务归属单位。村民小组功能已停用：新数据不创建小组、不写入小组关联，不参与权限、查询、统计、报表或同步冲突判定。

| 表 | 关键字段 | 说明 |
|---|---|---|
| towns | id、name、status | 当前一般只有一个乡镇，但仍建表 |
| villages | id、town_id、name、code、status | 行政村；code 仅保留旧数据兼容，新数据不写入 |
| village_groups | id、village_id、name、code、status | 历史兼容表，新业务停用 |

索引：

| 表 | 索引 |
|---|---|
| villages | town_id、status |
| village_groups | village_id、status（仅兼容旧数据包） |

## 10. 人员表

### persons

人员主表只保存相对稳定的当前基础信息和当前状态摘要。

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 人员 ID |
| name | text | 姓名 |
| former_name | text nullable | 曾用名 |
| gender | text | 性别 |
| id_card_no | text nullable | 身份证号，加密或脱敏索引配合 |
| id_card_hmac | text nullable | 身份证号带密钥 HMAC，用于查重，不使用裸 SHA256 |
| birth_date | text nullable | 出生日期 |
| ethnicity | text nullable | 民族 |
| political_status | text nullable | 政治面貌 |
| photo_attachment_id | text nullable | 照片附件 |
| current_town_id | text | 当前乡镇 |
| current_village_id | text | 当前村 |
| current_group_id | text nullable | 历史兼容字段，新写入始终为 null |
| registered_address | text nullable | 户籍地址 |
| current_address | text nullable | 现住址 |
| contact_phone | text nullable | 联系电话 |
| residence_status | text | 居住状态：常住本村、临时外出、长期外出、返乡居住、外来居住、未核实 |
| employment_status | text nullable | 当前就业状态：务农、外出务工、本地务工、灵活就业、个体经营、无业、学生、退休等 |
| education_level | text | 最高学历：未上学、小学、初中、高中、中专/中职、大专、本科、研究生及以上、未核实 |
| school_status | text | 在校状态：在校、未在校、辍学、失学、已毕业、不适用、未核实 |
| school_stage | text nullable | 就读阶段：幼儿园、小学、初中、高中、大学/高职、其他 |
| school_name | text nullable | 学校名称 |
| school_grade | text nullable | 年级/班级 |
| marital_status | text | 婚姻状态：未婚、已婚、离异、丧偶、未核实 |
| death_date | text nullable | 死亡日期，用于当年死亡人口统计 |
| work_ability_status | text | 劳动能力：有劳动能力、部分劳动能力、无劳动能力、未核实 |
| labor_skill_type | text nullable | 技能类型：电工、焊工、驾驶员、厨师、护理员、电商、农机手等 |
| is_return_entrepreneur | integer | 是否返乡创业 |
| is_new_professional_farmer | integer | 是否新型职业农民 |
| receives_dibao | integer | 是否低保人口 |
| receives_extreme_poverty_support | integer | 是否特困供养人员 |
| disability_level | text nullable | 残疾等级 |
| disability_type | text nullable | 残疾类型 |
| is_left_behind_child | integer | 是否留守儿童 |
| is_veteran | integer | 是否退役军人 |
| population_status | text | normal、dead、moved_out、moved_in、cancelled、missing、temporary |
| current_summary | text nullable | 当前业务摘要，JSON |

年龄规则：

| 项目 | 规则 |
|---|---|
| 主表 | 存 birth_date，不长期存固定年龄 |
| 页面 | 年龄动态计算 |
| 年度快照 | 可保存当年年龄或年龄段 |

索引：

| 索引 | 字段 |
|---|---|
| idx_person_id_card_hmac | id_card_hmac |
| idx_person_name | name |
| idx_person_village_status | current_village_id、population_status |
| idx_persons_education_school | education_level、school_status、current_village_id、status |
| idx_persons_marital_status | marital_status、current_village_id、status |
| idx_persons_special_groups | 特殊群体布尔字段组合、current_village_id、status |

家庭归属权威来源：

| 项目 | 规则 |
|---|---|
| 当前家庭 | 以 household_memberships 中 is_current=1 的记录为准 |
| 人员主表 | 不再保存 household_id，避免人员表和家庭成员表双来源不一致 |
| 当前户主 | household_memberships.is_household_head=1 且 is_current=1 |

### person_status_events

用于记录死亡、迁入、迁出、注销、失联等人口状态变化。

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 事件 ID |
| person_id | text | 人员 ID |
| event_type | text | death、move_in、move_out、cancel、missing、restore |
| event_date | text | 业务日期 |
| reason | text nullable | 原因 |
| proof_attachment_id | text nullable | 证明附件 |
| old_status | text | 原状态 |
| new_status | text | 新状态 |

### population_events

用于补充记录出生、死亡、迁入、迁出等年度人口事件。当前看板死亡人口优先读取 `persons.death_date` 和 `person_status_events`，该表作为后续人口自然增长和迁移流水的扩展入口。

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 事件 ID |
| person_id | text nullable | 关联人员，可为空用于汇总导入 |
| village_id | text | 所属村 |
| event_type | text | birth、death、move_in、move_out |
| event_date | text | 业务日期 |
| count_delta | integer | 人口增减数，出生/迁入为正，死亡/迁出为负 |
| source | text | 数据来源 |
| remark | text nullable | 备注 |

### custom_field_definitions / custom_field_values

用于承载未来新增的扩展字段，避免频繁改主表。

| 表 | 关键字段 | 说明 |
|---|---|---|
| custom_field_definitions | id、object_type、field_key、field_name、value_type、status | 定义人员、家庭、年度记录等对象的扩展字段 |
| custom_field_values | id、definition_id、object_type、object_id、value_json、year、status | 保存扩展字段值 |

规则：

| 场景 | 规则 |
|---|---|
| 稳定核心字段 | 入主表，例如姓名、身份证、所属村、人口状态 |
| 临时或政策字段 | 进入扩展字段表 |
| 查询字段 | 常用扩展字段可增加索引或生成统计字段 |
| 删除字段 | 已使用字段只能停用，不物理删除 |

## 11. 家庭关系表

### households

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 家庭 ID |
| household_no | text | 户号 |
| town_id | text | 乡镇 |
| village_id | text | 村 |
| group_id | text nullable | 历史兼容字段，新写入始终为 null |
| head_person_id | text nullable | 当前户主 |
| registered_address | text nullable | 户籍地址 |
| current_address | text nullable | 现居住地址 |
| household_status | text | active、split、merged、moved_out、disabled |

### household_memberships

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 成员关系 ID |
| household_id | text | 家庭 ID |
| person_id | text | 人员 ID |
| relation_to_head | text | 与户主关系 |
| is_household_member | integer | 是否户籍成员 |
| is_current | integer | 是否当前有效 |
| effective_from | integer | 生效时间 |
| effective_to | integer nullable | 失效时间 |
| change_reason | text | 加入、迁出、分户、合户、纠错等 |

约束：

| 规则 | 实现 |
|---|---|
| 当前家庭只有一个户主 | 应用校验 + 唯一约束辅助 |
| 一个人当前只能属于一个户籍家庭 | person_id + is_current + is_household_member 唯一约束辅助 |
| 历史不覆盖 | 旧 membership 设置 effective_to，不直接覆盖 |

### kinship_relations

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 亲属关系 ID |
| person_id | text | 主体人员 |
| related_person_id | text | 关联人员 |
| relation_type | text | father、mother、spouse、child、sibling、grandparent 等 |
| is_current | integer | 是否当前有效 |
| effective_from | integer | 生效时间 |
| effective_to | integer nullable | 失效时间 |

规则：

| 关系 | 规则 |
|---|---|
| 配偶 | 成对展示，冲突时校验 |
| 父母子女 | 防循环 |
| 死亡迁出 | 不删除亲属关系，只改变人口状态 |

### guardianships

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 监护/照护关系 ID |
| person_id | text | 被监护或被照护人 |
| guardian_person_id | text | 监护/照护人 |
| guardian_type | text | minor、elderly、disabled、emergency |
| contact_priority | integer | 联系优先级 |
| is_current | integer | 是否当前有效 |

## 12. 年度业务表

### annual_snapshots

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 快照 ID |
| year | integer | 年度 |
| object_type | text | person、household、village、town |
| object_id | text | 对象 ID |
| snapshot_data | text | JSON 快照 |
| generated_by | text | 生成账号 |
| generated_at | integer | 生成时间 |
| batch_id | text | 结转批次 |

### medical_records

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 医保记录 ID |
| person_id | text | 人员 |
| year | integer | 年度 |
| status | text | paid、unpaid、exempt、remote_paid、pending |
| paid_at | text nullable | 缴费日期 |
| amount | integer nullable | 金额，分 |
| payment_place | text nullable | 缴费地 |
| exempt_reason | text nullable | 免缴原因 |
| proof_attachment_id | text nullable | 凭证附件 |

### social_security_records

字段类似 medical_records，增加 security_type、source、payment_place。

### welfare_records

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 民政记录 ID |
| person_id | text nullable | 个人对象 |
| household_id | text nullable | 家庭对象 |
| year | integer | 年度 |
| welfare_type | text | dibao、tekunn、disabled、relief 等 |
| status | text | active、inactive、pending、expired |
| certificate_no | text nullable | 证件号 |
| effective_from | text nullable | 生效日期 |
| effective_to | text nullable | 失效日期 |
| proof_attachment_id | text nullable | 证明附件 |

### employment_records / military_records

按年度记录就业、务工地点、退休、现役、退役、优抚等状态。

唯一约束：

| 表 | 约束 |
|---|---|
| medical_records | person_id + year 唯一 |
| social_security_records | person_id + year + security_type 唯一 |
| welfare_records | person_id/household_id + year + welfare_type 唯一 |

## 13. 标签表

### tags

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 标签 ID |
| name | text | 标签名 |
| category | text | 民政、医保、社保、就业、风险等 |
| tag_type | text | person、household、annual |
| status | text | active、disabled、merged |
| merged_to_tag_id | text nullable | 合并到的新标签 |

### tag_assignments

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 分配 ID |
| tag_id | text | 标签 |
| object_type | text | person、household、annual_record |
| object_id | text | 对象 |
| year | integer nullable | 年度标签时使用 |
| assigned_at | integer | 添加时间 |
| removed_at | integer nullable | 移除时间 |
| status | text | active、removed |

规则：

| 场景 | 规则 |
|---|---|
| 已使用标签 | 不物理删除，只能停用、改名、合并 |
| 停用标签 | 不允许新增使用 |
| 合并标签 | 保留历史 assignment，查询时可映射到新标签 |

## 14. 附件表

### attachments

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 附件 ID |
| original_name | text | 原始文件名 |
| storage_path | text | 加密文件相对路径 |
| mime_type | text | 文件类型 |
| size_bytes | integer | 文件大小 |
| content_hmac | text | 带密钥的内容 HMAC，用于去重和同步，避免普通内容摘要泄露相同文件信息 |
| encrypted_digest | text | 加密文件摘要，用于完整性校验 |
| encryption_key_id | text | 附件密钥标识 |
| attachment_status | text | active、voided、deleted |

### attachment_links

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 关联 ID |
| attachment_id | text | 附件 |
| object_type | text | person、household、medical_record、welfare_record 等 |
| object_id | text | 对象 |
| link_type | text | identity_card、hukou、proof、other |
| status | text | active、removed |

## 15. 报表和查询表

### saved_queries

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 查询 ID |
| name | text | 查询名称 |
| query_json | text | 条件 JSON |
| owner_user_id | text | 创建人 |
| scope | text | private、shared |

### report_templates

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 模板 ID |
| template_name | text | 模板名称 |
| version | integer | 模板版本 |
| file_path | text | 模板文件路径 |
| status | text | active、disabled |
| created_at | integer | 创建时间 |

### report_template_fields

保存模板字段和数据库字段映射。

### export_logs

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 导出日志 ID |
| user_id | text | 导出账号 |
| export_type | text | personal、household、report、custom |
| template_id | text nullable | 模板 ID |
| template_version | integer nullable | 模板版本 |
| query_json | text | 导出条件 |
| fields_json | text | 导出字段 |
| file_name | text | 文件名 |
| result | text | success、failed |
| created_at | integer | 时间 |

## 16. 批量和回滚表

### batch_operations

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 批次 ID |
| operation_type | text | batch_update、import、annual_rollover、rollback |
| query_json | text | 影响范围 |
| summary_json | text | 影响数量、字段 |
| status | text | prepared、committed、rolled_back、failed |
| created_by | text | 操作人 |
| created_at | integer | 时间 |

### rollback_points / rollback_items

| 表 | 说明 |
|---|---|
| rollback_points | 批量操作前的回滚点 |
| rollback_items | 每条对象修改前的数据快照或反向变更 |

规则：

| 场景 | 规则 |
|---|---|
| 批量修改 | 先生成 rollback_point，再事务执行 |
| 失败 | 事务回滚，记录失败日志 |
| 撤销 | 按 rollback_items 恢复，并写入 event_origin = system_restore 的 change_events |
| 关系回滚 | 家庭成员、亲属、标签、附件链接必须按关系表恢复，不能只恢复人员字段 |
| 回滚限制 | 已参与后续同步或被再次修改的数据，回滚前必须预览二次影响 |

## 17. 审计和变更日志表

### audit_logs

记录登录、导出、备份、恢复、同步、密钥、时间异常等操作。

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 日志 ID |
| log_type | text | login、export、backup、restore、sync、key、time、upgrade |
| user_id | text nullable | 用户 |
| object_type | text nullable | 对象类型 |
| object_id | text nullable | 对象 ID |
| action | text | 操作 |
| detail_json | text | 详情 |
| previous_hash | text nullable | 上一条日志哈希 |
| log_hash | text | 当前日志哈希 |
| created_at | integer | 时间 |

说明：日志存储在用户可物理控制的 U盘中，不能承诺绝对不可篡改；通过哈希链和 manifest 完整性校验实现篡改检测。

### change_events

所有可同步业务修改都必须写入 change_events。

| 字段 | 类型 | 说明 |
|---|---|---|
| change_id | text | UUID/ULID |
| replica_id | text | 产生变更的副本 |
| sequence_no | integer | 副本内递增序号 |
| object_type | text | 对象类型 |
| object_id | text | 对象 ID |
| operation | text | insert、update、archive、restore、void、link 等 |
| event_origin | text | local_edit、sync_apply、system_restore、import、annual_rollover |
| source_change_id | text nullable | 同步应用来源变更 ID，用于防止重复传播 |
| field_changes | text | 字段前后值 JSON |
| base_object_version | integer | 修改前版本 |
| new_object_version | integer | 修改后版本 |
| batch_id | text nullable | 批次 |
| actor | text | 操作账号 |
| device_info | text | 电脑信息 |
| created_at | integer | 时间 |

唯一约束：

| 约束 | 说明 |
|---|---|
| replica_id + sequence_no | 每个副本内递增且唯一 |
| change_id | 全局唯一 |

事件来源规则：

| event_origin | 说明 | 是否作为本副本新编辑继续传播 |
|---|---|---|
| local_edit | 本机人工新增、修改、归档 | 是 |
| import | 批量导入产生的本地变更 | 是 |
| annual_rollover | 年度结转产生的系统变更 | 是 |
| sync_apply | 从其他副本同步应用的变更 | 否，记录来源 source_change_id |
| system_restore | 回滚或恢复产生的变更 | 按恢复策略决定，必须人工确认 |

## 18. 同步表

### sync_states

记录本数据包对其他副本的同步位置。

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 状态 ID |
| local_replica_id | text | 本地副本 |
| remote_replica_id | text | 对端副本 |
| last_seen_sequence_no | integer | 已处理到的对端序号 |
| version_vector_json | text | 已知版本向量 |
| last_sync_session_id | text nullable | 最近同步会话 |
| updated_at | integer | 更新时间 |

### sync_sessions

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 同步会话 |
| data_family_id | text | 数据族 |
| replica_a_id | text | A 副本 |
| replica_b_id | text | B 副本 |
| mode | text | bidirectional、import_b_to_a、compare_only、exchange_package |
| status | text | scanning、conflict、prepared、committed、rolled_back、failed |
| backup_a_path | text nullable | A 同步前备份 |
| backup_b_path | text nullable | B 同步前备份 |
| started_at | integer | 开始 |
| finished_at | integer nullable | 结束 |

### sync_conflicts

| 字段 | 类型 | 说明 |
|---|---|---|
| id | text | 冲突 ID |
| sync_session_id | text | 同步会话 |
| conflict_type | text | field、duplicate_person、household、annual、tag、attachment |
| object_type | text | 对象类型 |
| object_id | text nullable | 对象 ID |
| base_value_json | text | 分叉前值 |
| a_value_json | text | A 值 |
| b_value_json | text | B 值 |
| severity | text | normal、important、blocking |
| resolution | text nullable | use_a、use_b、custom、keep_both、defer |
| resolved_value_json | text nullable | 最终值 |
| status | text | pending、resolved、deferred |
| resolved_by | text nullable | 处理账号 |
| resolved_at | integer nullable | 处理时间 |

同步事务规则：

| 步骤 | 说明 |
|---|---|
| 准备 | A/B 都创建同步恢复点 |
| 待提交 | 写入待提交状态 |
| 校验 | 校验数据约束和完整性 |
| 提交 | A/B 均成功后更新 sync_states |
| 中断 | 下次打开继续提交或回滚 |
| 单向导入 | 生成同步回执，避免 B 下次重复提交同一批变更 |
| 防重复传播 | sync_apply 事件不能被当成本地新编辑再次推回来源副本 |

## 19. 索引规划

| 查询场景 | 索引 |
|---|---|
| 身份证查重 | persons.id_card_hmac |
| 姓名查询 | persons.name / former_name COLLATE NOCASE，active partial index |
| 人员列表游标 | persons.updated_at DESC + id DESC，status <> deleted partial index |
| 村级人员列表 | persons.current_village_id + updated_at DESC + id DESC，status <> deleted partial index |
| 人口状态列表 | persons.population_status + updated_at DESC + id DESC，status <> deleted partial index |
| 年龄筛选 | persons.birth_date，直接比较 ISO 日期字符串 |
| 手机号查询 | persons.contact_phone COLLATE NOCASE，active partial index |
| 户号查询 | households.household_no COLLATE NOCASE |
| 教育/在校筛选 | persons.education_level + persons.school_status + current_village_id |
| 婚姻/婚育统计 | persons.marital_status + current_village_id |
| 劳动力统计 | persons.work_ability_status + persons.employment_status + current_village_id |
| 特殊群体筛选 | 低保、特困、残疾、留守儿童、退役军人字段 + current_village_id |
| 人口事件统计 | population_events.event_type + population_events.event_date + village_id |
| 家庭成员 | household_memberships.household_id + is_current |
| 人员家庭 | household_memberships.person_id + is_current |
| 年度医保 | medical_records.year + status |
| 某人年度记录 | medical_records.person_id + year |
| 标签筛选 | tag_assignments.tag_id + status |
| 附件查找 | attachment_links.object_type + object_id、attachments.content_hmac |
| 变更同步 | change_events.replica_id + sequence_no |
| 审计查询 | audit_logs.log_type + created_at |
| 看板统计 | persons.current_village_id、birth_date、residence_status、annual_snapshots.year |

姓名模糊查询补充：

| 方案 | 说明 |
|---|---|
| name_keyword | 保存姓名关键字或拼音首字母 |
| FTS | 如需要更强搜索，可评估 SQLite FTS，但首版可先不用 |

## 20. 数据迁移设计

| 项目 | 规则 |
|---|---|
| schema_version | package_meta 中保存当前结构版本 |
| SQL migration | 每次结构升级写 SQL migration，并升级 package_meta.schema_version |
| 升级前备份 | 数据库和附件索引升级前自动备份 |
| 失败回退 | 迁移失败回退到升级前备份 |
| 兼容检查 | 软件版本过低时禁止打开高版本数据包 |

迁移禁止事项：

| 禁止 | 原因 |
|---|---|
| 直接丢弃历史字段 | 会破坏往年记录 |
| 重建 ID | 会破坏同步和亲属关系 |
| 覆盖报表模板版本 | 会导致历史报表无法复现 |

## 21. 数据安全设计

| 项目 | 设计 |
|---|---|
| 登录密码 | 只存密码哈希，不存明文 |
| 数据库密钥 | 不直接等于登录密码，由登录密码解锁数据库密钥 |
| 恢复密钥 | 用于恢复或重置管理员访问，不直接明文存储 |
| 密钥轮换 | 支持恢复密钥重新生成并作废旧密钥 |
| 导出文件 | 脱离系统控制，必须记录日志，可脱敏和水印 |
| 本地缓存 | 不落明文；临时解密文件用后清理 |
| 日志防篡改 | audit_logs 哈希链 + package.manifest |
| 附件摘要 | 使用带密钥的内容 HMAC，不使用裸 SHA256 明文摘要暴露文件相同性 |

## 22. 页面和数据库对应原则

| 页面类型 | 数据库访问规则 |
|---|---|
| 列表页 | 只读查询，不直接写业务表 |
| 详情页 | 聚合读取主表、关系表、年度表、附件表 |
| 编辑页 | 调用 Application Service，事务写入业务表和 change_events |
| 批量页 | 必须生成 batch_operations 和 rollback_points |
| 同步页 | 必须写 sync_sessions、sync_conflicts、sync_states |
| 导出页 | 导出成功或失败都写 export_logs |
| 设置页 | 修改配置、账号、密钥必须写 audit_logs |

## 23. 首版落地建议

| 优先级 | 内容 |
|---|---|
| 必做 | 加密数据库 POC、U盘读写 POC、SQL migration POC、Drift DAO 兼容性 POC |
| 必做 | persons、households、household_memberships、annual records |
| 必做 | audit_logs、change_events、batch rollback |
| 必做 | 备份恢复、数据包完整性校验 |
| 第二阶段 | 双U盘同步、冲突处理工作台 |
| 第二阶段 | 报表模板版本化 |
| 第三阶段 | FTS 搜索、更多统计优化、更多硬件适配 |
