# 乡镇人口信息管理平台页面-数据映射设计

版本：v1.0  
日期：2026-07-20  
适用技术栈：Flutter Desktop / Riverpod / go_router / sqlite3mc / SQLite

## 1. 设计目标

本文档用于把页面、业务流程、数据库表和日志一一对应起来，避免出现：

| 问题 | 说明 |
|---|---|
| 有数据表但没有页面入口 | 数据无法维护 |
| 有页面但没有数据模型 | 页面无法落地 |
| 有操作但没有日志 | 无法追溯 |
| 有批量操作但没有回滚 | 误操作不可恢复 |
| 有同步页面但没有变更记录 | 无法判断冲突 |
| 家庭关系只在人员表里维护 | 分户、合户、亲属关系会混乱 |

统一规则：

| 页面类型 | 规则 |
|---|---|
| 查看页 | 只读 Repository，不直接写表 |
| 编辑页 | 通过 Application Service 写入，必须记录 change_events |
| 批量页 | 必须生成 batch_operations 和 rollback_points |
| 导出页 | 成功或失败都写 export_logs |
| 数据管理页 | 备份、恢复、同步、升级必须写 audit_logs |
| 设置页 | 账号、密钥、模板修改必须写 audit_logs |

开发范围规则：

| 阶段 | 页面范围 |
|---|---|
| MVP | 数据包、登录、行政村、人员、家庭、年度医保社保、基础查询、基础报表、备份恢复、审计日志 |
| MVP 必须内置 | change_events、audit_logs、UUID/ULID、object_version、软删除、batch_id |
| 第二阶段 | 双U盘同步、冲突处理工作台、复杂报表模板、复杂查询 |

行政村是所有页面的最小行政区划单位。页面和 Application Service 不读写村民小组，旧数据库字段仅作兼容保留。

## 2. 全局路由和守卫

| 路由 | 页面 | 守卫 |
|---|---|---|
| `/package/select` | 数据包选择 | 无 |
| `/package/create` | 新建数据包 | 无，完成后进入登录 |
| `/package/repair` | 数据包修复 | DataPackageGuard、RepairGuard |
| `/login` | 登录 | DataPackageGuard |
| `/app/dashboard/town` | 乡镇看板 | AuthGuard、PermissionGuard |
| `/app/dashboard/village/:villageId` | 单村看板 | AuthGuard、VillagePermissionGuard |
| `/app/people` | 人员列表 | AuthGuard、PermissionGuard |
| `/app/people/new` | 新增人员 | AuthGuard、PermissionGuard |
| `/app/people/:personId` | 个人档案 | AuthGuard、PermissionGuard |
| `/app/people/:personId/edit` | 编辑人员 | AuthGuard、PermissionGuard |
| `/app/households` | 家庭列表 | AuthGuard、PermissionGuard |
| `/app/households/:householdId` | 家庭档案 | AuthGuard、PermissionGuard |
| `/app/annual` | 年度业务 | AuthGuard、PermissionGuard |
| `/app/annual/rollover` | 年度结转 | AuthGuard、AdminGuard、MaintenanceGuard |
| `/app/query` | 高级查询 | AuthGuard、PermissionGuard |
| `/app/batch` | 批量处理 | AuthGuard、PermissionGuard |
| `/app/reports` | 报表中心 | AuthGuard、PermissionGuard |
| `/app/reports/templates` | 报表模板 | AuthGuard、AdminGuard |
| `/app/attachments` | 附件中心 | AuthGuard、PermissionGuard |
| `/app/data` | 数据管理 | AuthGuard、AdminGuard |
| `/app/data/backup` | 数据备份 | AuthGuard、AdminGuard、MaintenanceGuard |
| `/app/data/restore` | 数据恢复 | AuthGuard、AdminGuard、MaintenanceGuard |
| `/app/data/migrate` | 数据迁移 | AuthGuard、AdminGuard、MaintenanceGuard |
| `/app/data/health` | 数据体检 | AuthGuard、AdminGuard |
| `/app/data/sync` | 双U盘同步 | AuthGuard、AdminGuard、MaintenanceGuard |
| `/app/data/sync/:sessionId/conflicts` | 冲突处理 | AuthGuard、AdminGuard、MaintenanceGuard |
| `/app/audit` | 审计日志 | AuthGuard、AdminGuard |
| `/app/settings` | 系统设置 | AuthGuard、AdminGuard |

## 3. 页面总览映射

| 页面 | 主要读表 | 主要写表 | 关键日志 |
|---|---|---|---|
| 数据包选择 | package.json、package_meta | 无 | audit_logs 可选 |
| 新建数据包 | 无 | package_meta、replicas、users、towns、villages | audit_logs、key logs |
| 登录 | users、trusted_time_logs | trusted_time_logs、audit_logs | login log |
| 乡镇看板 | persons、households、person_status_events、年度业务表、tags | 无 | 无 |
| 单村看板 | persons、households、person_status_events、年度业务表、tag_assignments | 无 | 无 |
| 人员列表 | persons、household_memberships、tags | 无 | 无 |
| 个人档案 | persons、年度业务表、household_memberships、kinship_relations、attachments | 无 | 无 |
| 新增/编辑人员 | persons、villages、households、tags | persons、person_status_events、change_events | audit_logs、change_events |
| 家庭档案 | households、household_memberships、persons、kinship_relations | 无 | 无 |
| 家庭编辑 | households、household_memberships、kinship_relations | 对应关系表、change_events | audit_logs、change_events |
| 年度业务 | annual_snapshots、medical_records、social_security_records、welfare_records | 年度业务表、change_events | audit_logs、change_events |
| 高级查询 | 多业务表 | saved_queries | audit_logs 可选 |
| 批量处理 | 查询结果、多业务表 | batch_operations、rollback_points、业务表、change_events | batch logs |
| 报表中心 | report_templates、saved_queries、业务表 | export_logs | export_logs |
| 附件中心 | attachments、attachment_links | attachments、attachment_links、change_events | audit_logs |
| 数据体检 | 多业务表 | audit_logs 可选 | health check log |
| 备份恢复 | package_meta、manifest | backups、audit_logs | backup/restore logs |
| 双U盘同步 | change_events、sync_states、sync_sessions | sync_sessions、sync_conflicts、业务表 | sync logs |
| 审计日志 | audit_logs、change_events、export_logs | 无 | 无 |
| 系统设置 | users、roles、permissions、templates | 设置相关表 | audit_logs |

## 4. 数据包页面

### 4.1 数据包选择页

| 项目 | 内容 |
|---|---|
| 路由 | `/package/select` |
| 读数据 | U盘扫描结果、package.json 非敏感元信息 |
| 写数据 | 无 |
| 主要 Provider | usbDevicesProvider、packageDiscoveryProvider |
| 关键操作 | 扫描 U盘、选择数据包、校验完整性、进入登录 |

业务规则：

| 规则 | 说明 |
|---|---|
| 未登录不显示敏感数据 | 只显示乡镇名、数据包名、版本 |
| 完整性失败 | 进入修复/恢复页面，不允许登录写入 |
| 介质指纹变化 | 打开后允许读；写入前必须注册新副本 |

### 4.2 新建数据包页

| 项目 | 内容 |
|---|---|
| 路由 | `/package/create` |
| 写表 | package_meta、replicas、users、towns、villages、audit_logs |
| 关键服务 | CreatePackageService |

流程：

| 步骤 | 写入 |
|---|---|
| 设置乡镇 | towns |
| 添加行政村 | villages |
| 创建管理员 | users |
| 生成恢复密钥 | key audit log |
| 初始化副本 | package_meta、replicas |

## 5. 登录页

| 项目 | 内容 |
|---|---|
| 路由 | `/login` |
| 读表 | users、trusted_time_logs、package_meta |
| 写表 | trusted_time_logs、audit_logs |
| Provider | authSessionProvider、trustedTimeProvider |

业务规则：

| 场景 | 处理 |
|---|---|
| 管理员登录 | 校验密码，解锁数据库密钥 |
| 临时账号登录 | 校验密码、有效期、村级权限、时间回退 |
| 时间倒退 | 禁止临时账号登录，管理员可确认 |
| 密码错误 | 记录失败日志，可设置失败次数限制 |
| 恢复密钥重置 | 只允许重置管理员访问，写密钥日志 |

## 6. 看板页面

### 6.1 乡镇总览看板

| 项目 | 内容 |
|---|---|
| 路由 | `/app/dashboard/town` |
| 读表 | persons、households、person_status_events、annual_snapshots、medical_records、social_security_records、welfare_records、employment_records、tag_assignments |
| 写表 | 无 |
| Provider | townDashboardProvider |

指标和数据来源：

| 指标 | 数据来源 |
|---|---|
| 行政村个数 | villages.status = active |
| 总人口 | persons.status <> deleted |
| 总户数 | households.household_status <> deleted |
| 常住人口 | 人口状态非死亡/注销/迁出，居住状态为常住本村、返乡居住或外来居住 |
| 年龄结构 | persons.birth_date，按统计年度 12 月 31 日计算 0-6、7-14、15-35、36-59、60岁以上 |
| 年龄指标 | 15-59、60+、65+、80+ 人口 / 常住人口 |
| 教育情况 | persons.education_level、school_status、school_stage |
| 教育指标 | 高中及以上、大专及以上 / 15岁以上人口；已入学适龄儿童 / 适龄儿童总数 |
| 婚育情况 | persons.marital_status、gender、birth_date、death_date、person_status_events |
| 婚育指标 | 出生率、死亡率、自然增长率、15-49岁女性 / 女性总人口 |
| 劳动力人口 | persons.work_ability_status、employment_status、labor_skill_type、is_return_entrepreneur、is_new_professional_farmer |
| 劳动力指标 | 劳动力、本地就业、外出务工、农业从业、返乡创业比例 |
| 特殊群体 | persons 低保、特困、残疾、留守儿童、退役军人等字段 |
| 特殊群体指标 | 低保、残疾、困难人口 / 常住人口；独居老人 / 老年人口 |
| 医保统计 | medical_records.year + status |
| 社保统计 | social_security_records.year + status |

下钻：

| 点击 | 跳转 |
|---|---|
| 某村 | `/app/dashboard/village/:villageId` |
| 医保未缴 | `/app/people?query=medical_unpaid` |
| 低保人数 | `/app/query?saved=welfare_active` |
| 异常数据 | `/app/data/health` |

公式帮助：

| 页面元素 | 行为 |
|---|---|
| 指标标题旁 `?` | 点击后显示计算公式、分子分母说明和阶段划分依据 |
| 年龄/教育/婚育/劳动力/特殊群体指标 | 必须提供 `formula` 和 `basis`，不得只显示百分比 |
| 比率单位 | 人口结构类默认百分比；出生率、死亡率、自然增长率按千分比显示 |

### 6.2 单村看板

| 项目 | 内容 |
|---|---|
| 路由 | `/app/dashboard/village/:villageId` |
| 读表 | 同乡镇看板，但增加 village_id 过滤 |
| 写表 | 无 |
| 权限 | 临时账号只能查看授权村 |

## 7. 人员页面

### 7.1 人员列表

| 项目 | 内容 |
|---|---|
| 路由 | `/app/people` |
| 读表 | persons、villages、household_memberships、tag_assignments |
| 写表 | 无 |
| Provider | peopleListProvider |

列表字段：

| 字段 | 来源 |
|---|---|
| 人员 | persons.name、gender；年龄仅由有效 id_card_no 中的出生日期动态计算，birth_date 只用于一致性检查，不作为年龄回退来源 |
| 村 / 家庭 | persons.current_village_id、household_memberships、households.household_no、is_household_head |
| 人口 / 居住状态 | persons.population_status、residence_status |
| 当前情况 | 学生优先显示 school_status 和 education_level，其他人员显示 employment_status |
| 重点标识 | persons 中低保、特困、残疾、留守儿童、退役军人等字段与 tag_assignments 汇总；默认最多显示两项，其余显示数量 |
| 联系电话 | persons.contact_phone；列表默认脱敏显示，完整信息在个人档案中查看 |
| 数据状态 | household_memberships、contact_phone、birth_date、id_card_no、residence_status、updated_at 汇总资料缺失、出生日期待校正、待核实和长期未更新状态 |

学历、婚姻等专项字段不作为默认列表列，继续用于组合筛选并在个人档案中完整展示。身份证号支持关键词检索，但不在默认列表展示。

筛选条件：

| 条件 | 数据字段 |
|---|---|
| 关键词 | 姓名、身份证号、手机号、户号 |
| 行政范围 | current_village_id |
| 人口/居住/就业状态 | population_status、residence_status、employment_status |
| 年龄 | id_card_no 中的出生日期 |
| 教育/在校 | education_level、school_status |
| 婚姻/劳动能力 | marital_status、work_ability_status |
| 特殊群体 | 特殊群体字段任一为 true 或残疾等级/类型已登记 |
| 未入户 | household_memberships.is_current 缺失 |

分页与搜索规则：

| 项目 | 规则 |
|---|---|
| 默认排序 | persons.updated_at DESC、persons.id DESC，保证游标稳定 |
| 翻页 | 每次读取 31 条、展示 30 条；使用末条 updated_at + id 作为下一页游标，不使用 OFFSET |
| 总数 | 翻页不执行同步 COUNT；列表显示本页人数和当前页码 |
| 上一页 | 页面保存本次筛选会话的历史游标；筛选变化后清空游标栈 |
| 身份证关键词 | 规范化后使用 id_card_hmac 精确查询 |
| 手机号关键词 | 完整手机号精确查询，其他较长数字使用手机号/户号前缀查询 |
| 姓名关键词 | 姓名、曾用名、户号前缀查询，不执行跨字段包含扫描 |

### 7.2 个人档案

| 项目 | 内容 |
|---|---|
| 路由 | `/app/people/:personId` |
| 读表 | persons、person_status_events、household_memberships、kinship_relations、guardianships、年度业务表、attachments |
| 写表 | 无 |

标签页：

| 标签页 | 数据来源 |
|---|---|
| 基本信息 | persons |
| 教育情况 | education_level、school_status、school_stage、school_name、school_grade |
| 婚育与劳动力 | marital_status、death_date、work_ability_status、labor_skill_type、employment_status、is_return_entrepreneur、is_new_professional_farmer |
| 特殊群体 | 低保、特困、残疾等级/类型、留守儿童、退役军人 |
| 家庭关系 | household_memberships、kinship_relations |
| 年度记录 | medical_records、social_security_records、welfare_records、employment_records |
| 附件 | attachments、attachment_links |
| 变更历史 | change_events、audit_logs |

### 7.3 新增/编辑人员

| 项目 | 内容 |
|---|---|
| 路由 | `/app/people/new`、`/app/people/:personId/edit` |
| 读表 | persons、villages、households、tags |
| 写表 | persons、person_status_events、household_memberships、tag_assignments、change_events、audit_logs |
| 服务 | PersonApplicationService |

保存流程：

| 步骤 | 规则 |
|---|---|
| 身份证校验 | 校验位、出生日期、性别 |
| 查重 | id_card_hmac 查重 |
| 家庭绑定 | 当前户籍家庭唯一 |
| 状态变更 | 死亡、迁出等写 person_status_events |
| 人口画像 | 教育、婚姻、劳动能力、特殊群体字段随人员主档案保存，用于看板、查询和报表快速统计 |
| 事务写入 | persons + 关系表 + change_events 一起提交 |
| 日志 | 写字段级 change_events |

## 8. 家庭页面

### 8.1 家庭列表

| 项目 | 内容 |
|---|---|
| 路由 | `/app/households` |
| 读表 | households、household_memberships、persons、tag_assignments |
| 写表 | 无 |

### 8.2 家庭档案

| 项目 | 内容 |
|---|---|
| 路由 | `/app/households/:householdId` |
| 读表 | households、household_memberships、persons、kinship_relations、guardianships、welfare_records、attachments |
| 写表 | 无 |

展示：

| 区域 | 数据 |
|---|---|
| 家庭基本信息 | households |
| 当前成员 | household_memberships.is_current = true |
| 历史成员 | household_memberships.effective_to 不为空 |
| 家庭标签 | tag_assignments |
| 亲属关系 | kinship_relations |
| 民政记录 | welfare_records |

### 8.3 分户/合户/户主变更

| 操作 | 写表 | 校验 |
|---|---|---|
| 分户 | households、household_memberships、change_events | 当前成员唯一 |
| 合户 | households、household_memberships、change_events | 目标家庭一个户主 |
| 户主变更 | households.head_person_id、household_memberships | 当前户主唯一 |
| 亲属维护 | kinship_relations、guardianships | 防循环、配偶成对 |

## 9. 年度业务页面

| 项目 | 内容 |
|---|---|
| 路由 | `/app/annual` |
| 读表 | annual_snapshots、medical_records、social_security_records、welfare_records、employment_records、military_records |
| 写表 | 年度业务表、change_events、audit_logs |

子页面：

| 页面 | 读写表 |
|---|---|
| 年度结转 | annual_snapshots、batch_operations、rollback_points |
| 医保维护 | medical_records |
| 社保维护 | social_security_records |
| 民政优抚 | welfare_records、military_records |
| 就业维护 | employment_records |

年度结转流程：

| 步骤 | 写入 |
|---|---|
| 预览 | 不写业务表 |
| 确认 | batch_operations |
| 生成快照 | annual_snapshots |
| 生成待确认记录 | 年度业务表 |
| 回滚点 | rollback_points、rollback_items |
| 日志 | audit_logs、change_events |

## 10. 高级查询页面

| 项目 | 内容 |
|---|---|
| 路由 | `/app/query` |
| 读表 | persons、households、年度业务表、tags、attachments |
| 写表 | saved_queries |
| Provider | advancedQueryProvider |

查询条件对应：

| 条件 | 表 |
|---|---|
| 所属村 | persons、villages |
| 年龄段 | persons.birth_date 或 annual_snapshots |
| 教育情况 | persons.education_level、school_status、school_stage |
| 婚育情况 | persons.marital_status、gender、birth_date、death_date |
| 劳动力 | persons.work_ability_status、employment_status、labor_skill_type、is_return_entrepreneur、is_new_professional_farmer |
| 特殊群体 | persons 低保、特困、残疾、留守儿童、退役军人字段 |
| 医保状态 | medical_records |
| 社保状态 | social_security_records |
| 低保残疾 | welfare_records |
| 家庭标签 | tag_assignments |
| 附件缺失 | attachment_links |

规则：

| 操作 | 处理 |
|---|---|
| 保存查询 | saved_queries |
| 转批量修改 | 带 query_json 进入批量处理 |
| 转报表导出 | 带 query_json 进入报表中心 |

首版查询限制：

| 限制 | 说明 |
|---|---|
| 条件类型 | 先支持等于、不等于、包含、为空、不为空、范围、年度 |
| 组合方式 | 先支持同一层级 AND；OR 条件通过预设模板逐步开放 |
| 字段范围 | 先开放人员、所属村、家庭、教育、婚育、劳动力、特殊群体、医保社保、标签常用字段 |
| 自定义 SQL | 页面不允许用户输入 SQL |
| 性能保护 | 查询前估算条件，超大范围批量操作必须二次确认 |

## 11. 批量处理页面

| 项目 | 内容 |
|---|---|
| 路由 | `/app/batch` |
| 读表 | 查询结果对应表 |
| 写表 | batch_operations、rollback_points、rollback_items、业务表、change_events、audit_logs |

流程：

| 步骤 | 写入 |
|---|---|
| 条件筛选 | 不写 |
| 影响预览 | 不写 |
| 二次确认 | 不写 |
| 创建批次 | batch_operations |
| 创建回滚点 | rollback_points、rollback_items |
| 执行业务修改 | 对应业务表 |
| 记录变更 | change_events，event_origin = local_edit 或 import |
| 完成日志 | audit_logs |

禁止：

| 禁止项 | 原因 |
|---|---|
| 无预览直接修改 | 风险太高 |
| 跨年度无确认修改 | 可能破坏历史 |
| 物理删除人员 | 会破坏家庭和报表 |

回滚规则：

| 场景 | 规则 |
|---|---|
| 字段回滚 | 恢复 rollback_items 中的修改前值 |
| 家庭关系回滚 | 恢复 household_memberships、kinship_relations 的生效/失效状态 |
| 标签回滚 | 恢复 tag_assignments 的添加或移除状态 |
| 附件链接回滚 | 恢复 attachment_links，不直接删除加密附件文件 |
| 回滚日志 | 写 event_origin = system_restore 的 change_events |
| 二次影响 | 如果批量操作后的数据又被修改或同步，回滚前必须显示影响预览 |

## 12. 报表中心

| 项目 | 内容 |
|---|---|
| 路由 | `/app/reports` |
| 读表 | report_templates、report_template_fields、saved_queries、业务表 |
| 写表 | export_logs |

导出流程：

| 步骤 | 规则 |
|---|---|
| 选择模板 | report_templates.status = active |
| 选择条件 | 年度、村、组、标签、保存查询 |
| 字段映射 | report_template_fields |
| 预览 | 展示人数、字段、模板版本 |
| 导出 | Excel/PDF/CSV |
| 日志 | 成功或失败写 export_logs |

内置模板：

| 模板 | 字段重点 |
|---|---|
| 人员基础台账 | 姓名、性别、身份证、村、户号、人口/居住/就业状态 |
| 教育劳动力台账 | 学历、在校状态、就读阶段、婚姻、劳动能力、就业状态、技能、返乡创业、新型职业农民 |
| 特殊群体帮扶台账 | 低保、特困、残疾、留守儿童、退役军人 |

模板管理：

| 操作 | 写表 |
|---|---|
| 新增模板 | report_templates、report_template_fields |
| 修改模板 | 新增 version，不覆盖旧版本 |
| 停用模板 | report_templates.status |

## 13. 附件中心

| 项目 | 内容 |
|---|---|
| 路由 | `/app/attachments` |
| 读表 | attachments、attachment_links |
| 写表 | attachments、attachment_links、change_events、audit_logs |

流程：

| 操作 | 规则 |
|---|---|
| 上传 | 计算带密钥的内容 HMAC，写加密文件和 attachments |
| 关联 | 写 attachment_links |
| 预览 | 临时解密，用后清理 |
| 作废 | 修改 attachment_status，保留历史 |
| 删除 | 仅允许删除非关键或错误上传附件，必须留日志 |

## 14. 数据管理页面

### 14.1 备份

| 项目 | 内容 |
|---|---|
| 读 | package_meta、package.manifest |
| 写 | backups、audit_logs |

规则：

| 类型 | 说明 |
|---|---|
| 本盘回滚备份 | 用于误操作回滚 |
| 外部灾备备份 | 用于 U盘损坏恢复 |

### 14.2 恢复

| 项目 | 内容 |
|---|---|
| 读 | backup manifest |
| 写 | 数据库、附件、audit_logs |

流程：

| 步骤 | 规则 |
|---|---|
| 选择备份 | 校验完整性 |
| 身份验证 | 管理员密码或恢复密钥 |
| 恢复前备份 | 必须执行 |
| 恢复 | 数据库和附件一起恢复 |
| 校验 | 恢复后完整性校验 |

### 14.3 双U盘同步

| 项目 | 内容 |
|---|---|
| 路由 | `/app/data/sync` |
| 读表 | package_meta、replicas、change_events、sync_states |
| 写表 | sync_sessions、sync_conflicts、audit_logs |

阶段说明：双U盘同步页面属于第二阶段功能，但 `change_events`、`sync_states` 的基础结构必须从 MVP 开始写入和维护。

### 14.4 冲突处理

| 项目 | 内容 |
|---|---|
| 路由 | `/app/data/sync/:sessionId/conflicts` |
| 读表 | sync_conflicts、change_events、业务表 |
| 写表 | sync_conflicts、业务表、sync_states、audit_logs、change_events |

冲突操作映射：

| 操作 | 写入 |
|---|---|
| 使用 A | sync_conflicts.resolution = use_a |
| 使用 B | sync_conflicts.resolution = use_b |
| 自定义合并 | sync_conflicts.resolution = custom，写 resolved_value_json |
| 保留两条 | sync_conflicts.resolution = keep_both |
| 暂不处理 | sync_conflicts.status = deferred |
| 执行同步 | 业务表、sync_states、change_events、audit_logs；同步应用写 event_origin = sync_apply |

### 14.5 数据体检

| 检查 | 读表 |
|---|---|
| 身份证重复 | persons.id_card_hmac |
| 家庭无户主 | households、household_memberships |
| 一人多户 | household_memberships |
| 亲属循环 | kinship_relations |
| 死亡仍参保 | persons、medical_records、social_security_records |
| 低保缺附件 | welfare_records、attachment_links |
| 标签异常 | tags、tag_assignments |
| 出生日期缺失 | persons.birth_date |
| 教育/婚姻/劳动能力异常 | persons.education_level、marital_status、work_ability_status 不在选项集内 |

## 15. 审计日志页面

| 项目 | 内容 |
|---|---|
| 路由 | `/app/audit` |
| 读表 | audit_logs、change_events、export_logs、sync_sessions |
| 写表 | 无 |

筛选：

| 条件 | 字段 |
|---|---|
| 时间 | created_at |
| 账号 | user_id、actor |
| 操作类型 | log_type、operation |
| 对象 | object_type、object_id |
| 批次 | batch_id |

## 16. 系统设置页面

| 页面 | 读表 | 写表 |
|---|---|---|
| 乡镇信息 | towns、villages | 对应行政区划表、audit_logs |
| 账号权限 | users、roles、permissions | users、role links、audit_logs |
| 恢复密钥 | package_meta、audit_logs | 密钥元信息、audit_logs |
| 读卡器配置 | 本地配置 | 本地配置、audit_logs |
| 报表模板配置 | report_templates | report_templates、report_template_fields |

规则：

| 操作 | 规则 |
|---|---|
| 行政村删除 | 已使用时只能停用 |
| 行政村状态 | 启用使用绿色圆点和文字，停用使用红色圆点和文字 |
| 行政村启停 | 使用开关操作；停用前二次确认；至少保留一个启用村；写入 change_events 和 audit_logs |
| 临时账号 | 必须设置有效期和权限范围 |
| 恢复密钥轮换 | 旧密钥作废，新密钥生成，写密钥日志 |
| 报表模板修改 | 新版本，不覆盖旧版本 |

## 17. 页面状态和业务状态对应

| 状态 | 页面表现 | 数据来源 |
|---|---|---|
| loading | 加载中 | AsyncValue.loading |
| empty | 空列表 | 查询结果为空 |
| error | 错误提示 | Repository/Application 异常 |
| readonly | 只读模式 | 权限或未注册副本 |
| locked | 数据包锁定 | locks/package.lock |
| maintenance | 同步/恢复/升级中 | Operation Provider |
| conflict | 存在冲突 | sync_conflicts |
| dirty | 表单未保存 | Form Provider |

## 18. 开发顺序建议

| 顺序 | 页面 | 依赖 |
|---|---|---|
| 0 | 技术 POC 页面/命令 | 加密数据库、U盘写入、未签名运行 |
| 1 | 数据包选择、新建、登录 | package_meta、users、replicas、trusted_time_logs |
| 2 | 数据内核不可见能力 | audit_logs、change_events、object_version、batch_id |
| 3 | 乡镇/行政村设置 | towns、villages |
| 4 | 人员列表、个人档案 | persons、person_status_events |
| 5 | 家庭列表、家庭档案 | households、household_memberships、kinship_relations |
| 6 | 年度业务 | annual_snapshots、年度业务表 |
| 7 | 基础查询 | 业务表、saved_queries |
| 8 | 批量处理 | batch_operations、rollback_points |
| 9 | 基础报表和附件 | report_templates、export_logs、attachments、attachment_links |
| 10 | 数据管理 | backup、restore、health |
| 11 | 双U盘同步 | change_events、sync_states、sync_conflicts，第二阶段开始实现 UI |
| 12 | 审计日志和系统设置完善 | audit_logs、permissions |

## 19. 未决问题清单

| 问题 | 影响 |
|---|---|
| sqlite3mc 具体接入方式 | 影响 sqlite3 native assets、加密参数和打包 |
| 读卡器型号 | 影响 Windows/macOS 插件开发 |
| 固定报表模板样式 | 影响 report_template_fields 设计 |
| 是否需要打印功能 | 影响报表和个人档案页面 |
| 是否允许本机加密工作副本 | 影响 U盘性能和误拔恢复 |
| macOS 未签名运行流程 | 需要内部使用说明 |
