import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/dashboard/dashboard_models.dart';
import '../../application/dashboard/dashboard_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'dashboard_widgets.dart';

class VillageDashboardPage extends ConsumerWidget {
  const VillageDashboardPage({super.key, required this.villageId});

  final String villageId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final filter = DashboardFilter(
      year: DateTime.now().year,
      securityType: AnnualRecordOptions.defaultSecurityType,
    );
    final request = VillageDashboardRequest(
      villageId: villageId,
      filter: filter,
    );
    final dashboard = ref.watch(villageDashboardProvider(request));

    return WorkbenchPageScaffold(
      title: '单村看板',
      description: '展示本村人口、户数、医保社保、异常数据和年度统计。',
      type: WorkbenchPageType.dashboard,
      parentLabel: '乡镇总览',
      onBack: () => context.go('/app/dashboard/town'),
      backTooltip: '返回乡镇看板',
      metadata: [WorkbenchPageMeta(label: '统计年度', value: '${filter.year} 年')],
      secondaryActions: [
        DashboardHeaderIconAction(
          tooltip: '刷新看板',
          icon: Icons.refresh_rounded,
          onPressed: writeContext == null
              ? null
              : () => ref.invalidate(villageDashboardProvider(request)),
        ),
      ],
      children: [
        if (writeContext == null)
          const ListTile(
            leading: Icon(Icons.lock_outline_rounded),
            title: Text('请先打开并登录数据包'),
          )
        else ...[
          dashboard.when(
            data: (data) {
              if (data == null) {
                return const ListTile(
                  leading: Icon(Icons.error_outline_rounded),
                  title: Text('村不存在或已停用'),
                );
              }
              return _VillageDashboardContent(data: data);
            },
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => ListTile(
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('单村看板加载失败'),
              subtitle: Text('$error'),
            ),
          ),
        ],
      ],
    );
  }
}

class _VillageDashboardContent extends StatelessWidget {
  const _VillageDashboardContent({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _VillageSummaryStrip(data: data),
        const SizedBox(height: 18),
        _VillageAgePanel(data: data),
        const SizedBox(height: 14),
        _VillageIssuePanel(data: data),
        const SizedBox(height: 18),
        const DashboardSectionHeader(
          title: '本村画像',
          subtitle: '教育、劳动力、婚育和特殊群体按同一统计口径展示',
          icon: Icons.account_tree_outlined,
        ),
        const SizedBox(height: 10),
        _VillagePopulationModules(data: data),
        const SizedBox(height: 18),
        const DashboardSectionHeader(
          title: '结构明细',
          subtitle: '人口、居住、就业、家庭、医保和社保构成',
          icon: Icons.assignment_outlined,
        ),
        const SizedBox(height: 10),
        _VillageDistributionPanel(data: data),
      ],
    );
  }
}

class _VillageSummaryStrip extends StatelessWidget {
  const _VillageSummaryStrip({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardSummaryStrip(
      title: '本村摘要',
      subtitle: '${data.villageName} · ${data.year} 年 · ${data.securityType}',
      metrics: [
        DashboardSummaryMetric(
          label: '总人口',
          value: formatCount(data.totalPeople),
          icon: Icons.people_alt_outlined,
          emphasis: true,
        ),
        DashboardSummaryMetric(
          label: '家庭户',
          value: formatCount(data.householdCount),
          icon: Icons.home_work_outlined,
        ),
        DashboardSummaryMetric(
          label: '常住人口',
          value: formatCount(data.residentPeople),
          detail: formatPercent(data.residentPeople, data.totalPeople),
          icon: Icons.home_outlined,
        ),
        DashboardSummaryMetric(
          label: '劳动力',
          value: formatCount(data.labor.laborCount),
          detail: formatPercent(data.labor.laborCount, data.residentPeople),
          icon: Icons.engineering_outlined,
        ),
        DashboardSummaryMetric(
          label: '60岁以上',
          value: formatCount(data.ageStructure.elderly60PlusCount),
          detail: formatPercent(
            data.ageStructure.elderly60PlusCount,
            data.residentPeople,
          ),
          icon: Icons.elderly_outlined,
        ),
        DashboardSummaryMetric(
          label: '困难群众',
          value: formatCount(data.specialGroups.difficultPeopleCount),
          detail: formatPercent(
            data.specialGroups.difficultPeopleCount,
            data.residentPeople,
          ),
          icon: Icons.volunteer_activism_outlined,
        ),
        DashboardSummaryMetric(
          label: '自然净增',
          value: formatCount(data.fertility.netGrowthCount),
          detail:
              '出生 ${formatCount(data.fertility.newbornCount)} · 死亡 ${formatCount(data.fertility.deathCount)}',
          icon: Icons.trending_up_rounded,
          warning: data.fertility.netGrowthCount < 0,
        ),
      ],
    );
  }
}

class _VillageIssuePanel extends StatelessWidget {
  const _VillageIssuePanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      key: const ValueKey('village_dashboard_issue_panel'),
      title: '本村处置清单',
      subtitle: '优先核查未入户、无户主、证件缺失和死亡仍参保记录',
      icon: Icons.report_problem_outlined,
      accentColor: Theme.of(context).colorScheme.error,
      child: DashboardIssueList(issues: data.issues),
    );
  }
}

class _VillageAgePanel extends StatelessWidget {
  const _VillageAgePanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      key: const ValueKey('village_dashboard_age_panel'),
      title: '年龄模块',
      subtitle: '按本村常住人口展示五段年龄结构和老龄化口径。',
      icon: Icons.stacked_bar_chart_rounded,
      accentColor: const Color(0xFF2F6F9F),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '年龄分段依据',
          body:
              '幼童 0-6岁、儿童 7-14岁、青年 15-35岁、中年 36-59岁、老年 60岁以上；各段占比 = 该年龄段人数 / 常住人口。',
          basis:
              '年龄按统计年度 12 月 31 日由出生日期动态计算；常住人口按居住状态为常住本村、返乡居住或外来居住，且未死亡、未注销、未迁出统计。',
        ),
      ),
      child: Column(
        children: [
          DashboardAgeProfile(
            structure: data.ageStructure,
            total: data.residentPeople,
          ),
          const SizedBox(height: 12),
          DashboardAgeMetricGrid(metrics: data.ageStructure.metrics),
        ],
      ),
    );
  }
}

class _VillagePopulationModules extends StatelessWidget {
  const _VillagePopulationModules({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardDistributionGrid(
      minSectionWidth: 420,
      spacing: 14,
      itemHeight: 424,
      sections: [
        _VillageEducationPanel(data: data),
        _VillageLaborPanel(data: data),
        _VillageFertilityPanel(data: data),
        _VillageSpecialGroupPanel(data: data),
      ],
    );
  }
}

class _VillageEducationPanel extends StatelessWidget {
  const _VillageEducationPanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '教育情况',
      subtitle: '本村学历层次、在校学生和失学风险。',
      icon: Icons.school_outlined,
      accentColor: const Color(0xFF2F6F9F),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '教育指标公式',
          body:
              '高中及以上学历占比 = 高中及以上人口 / 15岁以上人口；大专及以上占比 = 大专及以上人口 / 15岁以上人口；义务教育适龄儿童入学率 = 已入学适龄儿童 / 适龄儿童总数。',
          basis: '适龄儿童默认按 6-14 岁统计；学历采用个人档案最高学历。',
        ),
      ),
      child: Column(
        children: [
          DashboardCountList(
            items: data.education.levelCounts,
            total: data.residentPeople,
            preferredColumns: 2,
          ),
          const SizedBox(height: 10),
          DashboardKeyValueList(
            preferredColumns: 2,
            items: [
              DashboardKeyValueItem(
                label: '在校学生数',
                count: data.education.studentCount,
              ),
              DashboardKeyValueItem(
                label: '辍学或失学未成年人',
                count: data.education.dropoutOrLostMinorCount,
                color: Theme.of(context).colorScheme.error,
              ),
            ],
          ),
          const SizedBox(height: 10),
          DashboardFormulaMetricGrid(metrics: data.education.metrics),
        ],
      ),
    );
  }
}

class _VillageLaborPanel extends StatelessWidget {
  const _VillageLaborPanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '劳动力人口',
      subtitle: '本村产业基础和就业去向。',
      icon: Icons.agriculture_outlined,
      accentColor: const Color(0xFF3F735A),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '劳动力指标公式',
          body:
              '劳动力占比 = 劳动力人数 / 常住人口；本地就业率 = 本地就业人数 / 劳动力人数；外出务工率 = 外出务工人数 / 劳动力人数；农业从业占比 = 务农人数 / 劳动力人数；返乡创业率 = 返乡创业人数 / 外出人口。',
          basis: '劳动力人数默认按 16-59 岁且有劳动能力或部分劳动能力统计。',
        ),
      ),
      child: Column(
        children: [
          DashboardKeyValueList(
            preferredColumns: 2,
            items: [
              DashboardKeyValueItem(
                label: '劳动力总数',
                count: data.labor.laborCount,
              ),
              DashboardKeyValueItem(
                label: '本地务农人数',
                count: data.labor.farmingCount,
              ),
              DashboardKeyValueItem(
                label: '本地非农就业人数',
                count: data.labor.localNonFarmCount,
              ),
              DashboardKeyValueItem(
                label: '外出务工人数',
                count: data.labor.migrantWorkerCount,
              ),
              DashboardKeyValueItem(
                label: '返乡创业人数',
                count: data.labor.returnEntrepreneurCount,
              ),
              DashboardKeyValueItem(
                label: '失业或待业人数',
                count: data.labor.unemployedCount,
              ),
              DashboardKeyValueItem(
                label: '技能人才',
                count: data.labor.skilledTalentCount,
              ),
              DashboardKeyValueItem(
                label: '新型职业农民',
                count: data.labor.newProfessionalFarmerCount,
              ),
            ],
          ),
          const SizedBox(height: 10),
          DashboardFormulaMetricGrid(metrics: data.labor.metrics),
        ],
      ),
    );
  }
}

class _VillageFertilityPanel extends StatelessWidget {
  const _VillageFertilityPanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '婚育情况',
      subtitle: '本村婚姻结构和年度自然增长。',
      icon: Icons.family_restroom_outlined,
      accentColor: const Color(0xFF8A7457),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '婚育指标公式',
          body:
              '出生率 = 年出生人口 / 年平均人口；死亡率 = 年死亡人口 / 年平均人口；自然增长率 = 出生率 - 死亡率；育龄妇女占比 = 15-49岁女性 / 女性总人口。',
          basis: '当前版本无完整年初年末快照时，用所选年度常住人口近似年平均人口；出生率和死亡率以千分率显示。',
        ),
      ),
      child: Column(
        children: [
          DashboardCountList(
            items: data.fertility.maritalCounts,
            total: data.residentPeople,
            preferredColumns: 2,
          ),
          const SizedBox(height: 10),
          DashboardKeyValueList(
            preferredColumns: 2,
            items: [
              DashboardKeyValueItem(
                label: '育龄妇女人数',
                count: data.fertility.reproductiveAgeWomenCount,
              ),
              DashboardKeyValueItem(
                label: '新生儿数量',
                count: data.fertility.newbornCount,
              ),
              DashboardKeyValueItem(
                label: '死亡人口',
                count: data.fertility.deathCount,
              ),
              DashboardKeyValueItem(
                label: '净增人口',
                count: data.fertility.netGrowthCount,
                color: data.fertility.netGrowthCount < 0
                    ? Theme.of(context).colorScheme.error
                    : Theme.of(context).colorScheme.primary,
              ),
            ],
          ),
          const SizedBox(height: 10),
          DashboardFormulaMetricGrid(metrics: data.fertility.metrics),
        ],
      ),
    );
  }
}

class _VillageSpecialGroupPanel extends StatelessWidget {
  const _VillageSpecialGroupPanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '特殊群体',
      subtitle: '本村民政、帮扶、养老、医疗和治理对象。',
      icon: Icons.diversity_1_outlined,
      accentColor: const Color(0xFF8D5A35),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '特殊群体指标公式',
          body:
              '低保人口占比 = 低保人数 / 常住人口；残疾人口占比 = 残疾人数 / 常住人口；独居老人占比 = 独居老人 / 老年人口；困难群众占比 = 困难人口 / 常住人口。',
          basis: '困难人口按低保、特困、残疾去重统计。',
        ),
      ),
      child: Column(
        children: [
          DashboardKeyValueList(
            preferredColumns: 2,
            items: [
              DashboardKeyValueItem(
                label: '低保户数',
                count: data.specialGroups.lowIncomeHouseholdCount,
              ),
              DashboardKeyValueItem(
                label: '低保人数',
                count: data.specialGroups.lowIncomePeopleCount,
              ),
              DashboardKeyValueItem(
                label: '特困供养人员',
                count: data.specialGroups.extremeSupportPeopleCount,
              ),
              DashboardKeyValueItem(
                label: '残疾人',
                count: data.specialGroups.disabledPeopleCount,
              ),
              DashboardKeyValueItem(
                label: '独居老人',
                count: data.specialGroups.livingAloneElderlyCount,
              ),
              DashboardKeyValueItem(
                label: '留守儿童',
                count: data.specialGroups.leftBehindChildrenCount,
              ),
              DashboardKeyValueItem(
                label: '退役军人',
                count: data.specialGroups.veteranCount,
              ),
            ],
          ),
          const SizedBox(height: 10),
          DashboardFormulaMetricGrid(metrics: data.specialGroups.metrics),
        ],
      ),
    );
  }
}

class _VillageDistributionPanel extends StatelessWidget {
  const _VillageDistributionPanel({required this.data});

  final VillageDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '结构明细',
      subtitle: '本村人口状态、性别、居住、就业、医保和社保构成。',
      icon: Icons.donut_small_outlined,
      accentColor: const Color(0xFF7A6A43),
      child: DashboardDistributionGrid(
        sections: [
          DashboardDistributionSection(
            title: '人口状态',
            items: data.populationStatusCounts,
            total: data.totalPeople,
          ),
          DashboardDistributionSection(
            title: '性别结构',
            items: data.genderCounts,
            total: data.totalPeople,
          ),
          DashboardDistributionSection(
            title: '居住状态',
            items: data.residenceStatusCounts,
            total: data.totalPeople,
          ),
          DashboardDistributionSection(
            title: '就业结构',
            items: data.employmentStatusCounts,
            total: data.totalPeople,
          ),
          DashboardDistributionSection(
            title: '家庭结构',
            items: data.householdStructureCounts,
            total: data.householdCount,
          ),
          DashboardDistributionSection(
            title: '医保状态',
            items: data.medicalStatusCounts,
            total: data.totalPeople,
          ),
          DashboardDistributionSection(
            title: '社保状态',
            items: data.socialStatusCounts,
            total: data.totalPeople,
          ),
        ],
      ),
    );
  }
}
