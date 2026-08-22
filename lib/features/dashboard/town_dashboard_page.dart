import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/dashboard/dashboard_models.dart';
import '../../application/dashboard/dashboard_service.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import 'dashboard_widgets.dart';

class TownDashboardPage extends ConsumerWidget {
  const TownDashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final writeContext = ref.watch(currentWriteContextProvider);
    final filter = DashboardFilter(
      year: DateTime.now().year,
      securityType: AnnualRecordOptions.defaultSecurityType,
    );
    final dashboard = ref.watch(townDashboardProvider(filter));

    return WorkbenchPageScaffold(
      title: '乡镇总览看板',
      description: '展示全乡镇人口、家庭、医保社保、异常数据和村级对比。',
      icon: Icons.dashboard_outlined,
      type: WorkbenchPageType.dashboard,
      metadata: [WorkbenchPageMeta(label: '统计年度', value: '${filter.year} 年')],
      secondaryActions: [
        DashboardHeaderIconAction(
          tooltip: '刷新看板',
          icon: Icons.refresh_rounded,
          onPressed: writeContext == null
              ? null
              : () => ref.invalidate(townDashboardProvider(filter)),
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
            data: (data) => _TownDashboardContent(data: data),
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (error, stackTrace) => ListTile(
              leading: const Icon(Icons.error_outline_rounded),
              title: const Text('乡镇看板加载失败'),
              subtitle: Text('$error'),
            ),
          ),
        ],
      ],
    );
  }
}

class _TownDashboardContent extends StatelessWidget {
  const _TownDashboardContent({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _TownSummaryStrip(data: data),
        const SizedBox(height: 18),
        _TownAgePanel(data: data),
        const SizedBox(height: 14),
        _TownIssuePanel(data: data),
        const SizedBox(height: 18),
        const DashboardSectionHeader(
          title: '人口画像',
          subtitle: '教育、劳动力、婚育和特殊群体按统一口径分组展示',
          icon: Icons.account_tree_outlined,
        ),
        const SizedBox(height: 10),
        _TownPopulationModules(data: data),
        const SizedBox(height: 18),
        const DashboardSectionHeader(
          title: '治理跟进',
          subtitle: '村级工作量、医保社保和基础结构用于日常核查',
          icon: Icons.assignment_outlined,
        ),
        const SizedBox(height: 10),
        _VillageComparisonTable(data: data),
        const SizedBox(height: 18),
        _TownStatusPanel(data: data),
      ],
    );
  }
}

class _TownSummaryStrip extends StatelessWidget {
  const _TownSummaryStrip({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardSummaryStrip(
      title: '乡镇摘要',
      subtitle: '${data.townName} · ${data.year} 年 · ${data.securityType}',
      metrics: [
        DashboardSummaryMetric(
          label: '行政村',
          value: formatCount(data.villageCount),
          icon: Icons.villa_outlined,
        ),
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

class _TownIssuePanel extends StatelessWidget {
  const _TownIssuePanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      key: const ValueKey('town_dashboard_issue_panel'),
      title: '异常处置',
      subtitle: '优先核查影响家庭关联、证件和年度缴费的数据',
      icon: Icons.report_problem_outlined,
      accentColor: Theme.of(context).colorScheme.error,
      child: DashboardIssueList(issues: data.issues),
    );
  }
}

class _TownAgePanel extends StatelessWidget {
  const _TownAgePanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      key: const ValueKey('town_dashboard_age_panel'),
      title: '年龄模块',
      subtitle: '按常住人口展示五段年龄结构和老龄化口径。',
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
        crossAxisAlignment: CrossAxisAlignment.start,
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

class _TownPopulationModules extends StatelessWidget {
  const _TownPopulationModules({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardDistributionGrid(
      minSectionWidth: 420,
      spacing: 14,
      itemHeight: 424,
      sections: [
        _EducationPanel(data: data),
        _LaborPanel(data: data),
        _FertilityPanel(data: data),
        _SpecialGroupPanel(data: data),
      ],
    );
  }
}

class _EducationPanel extends StatelessWidget {
  const _EducationPanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '教育情况',
      subtitle: '学历层次、在校学生和未成年人失学风险。',
      icon: Icons.school_outlined,
      accentColor: const Color(0xFF2F6F9F),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '教育指标公式',
          body:
              '高中及以上学历占比 = 高中及以上人口 / 15岁以上人口；大专及以上占比 = 大专及以上人口 / 15岁以上人口；义务教育适龄儿童入学率 = 已入学适龄儿童 / 适龄儿童总数。',
          basis: '适龄儿童默认按 6-14 岁统计；学历采用个人档案最高学历，年龄按统计年度 12 月 31 日计算。',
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

class _LaborPanel extends StatelessWidget {
  const _LaborPanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '劳动力人口',
      subtitle: '村庄产业基础和就业去向。',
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

class _FertilityPanel extends StatelessWidget {
  const _FertilityPanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '婚育情况',
      subtitle: '婚姻结构和年度自然增长趋势。',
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

class _SpecialGroupPanel extends StatelessWidget {
  const _SpecialGroupPanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '特殊群体',
      subtitle: '民政、帮扶、养老、医疗和基层治理对象。',
      icon: Icons.diversity_1_outlined,
      accentColor: const Color(0xFF8D5A35),
      trailing: const DashboardFormulaHelpButton(
        rule: DashboardMetricRule(
          title: '特殊群体指标公式',
          body:
              '低保人口占比 = 低保人数 / 常住人口；残疾人口占比 = 残疾人数 / 常住人口；独居老人占比 = 独居老人 / 老年人口；困难群众占比 = 困难人口 / 常住人口。',
          basis: '困难人口按低保、特困、残疾去重统计，避免重复相加。',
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

class _VillageComparisonTable extends StatelessWidget {
  const _VillageComparisonTable({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    final villages = [...data.villages]
      ..sort((a, b) {
        final workloadA = a.workloadCount;
        final workloadB = b.workloadCount;
        final workloadCompare = workloadB.compareTo(workloadA);
        if (workloadCompare != 0) return workloadCompare;
        return b.peopleCount.compareTo(a.peopleCount);
      });

    return DashboardPanel(
      title: '村级工作排行',
      subtitle: '按异常数量和医保待处理量排序，便于先定位需要跟进的村。',
      icon: Icons.leaderboard_outlined,
      accentColor: const Color(0xFF7A6A43),
      trailing: Chip(label: Text('${formatCount(data.villageCount)} 个村')),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
      child: villages.isEmpty
          ? const ListTile(
              leading: Icon(Icons.villa_outlined),
              title: Text('暂无村级数据'),
            )
          : _VillageWorkTable(villages: villages),
    );
  }
}

class _VillageWorkTable extends StatelessWidget {
  const _VillageWorkTable({required this.villages});

  final List<VillageDashboardSummary> villages;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 1060),
        child: Table(
          columnWidths: const {
            0: FixedColumnWidth(150),
            1: FixedColumnWidth(96),
            2: FixedColumnWidth(92),
            3: FixedColumnWidth(92),
            4: FixedColumnWidth(92),
            5: FixedColumnWidth(136),
            6: FixedColumnWidth(136),
            7: FixedColumnWidth(156),
            8: FixedColumnWidth(98),
          },
          border: TableBorder(
            horizontalInside: BorderSide(color: colorScheme.outlineVariant),
          ),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              decoration: BoxDecoration(color: colorScheme.surfaceContainer),
              children: const [
                _TableHeaderCell('村'),
                _TableHeaderCell('人口', numeric: true),
                _TableHeaderCell('户数', numeric: true),
                _TableHeaderCell('60岁+', numeric: true),
                _TableHeaderCell('外出', numeric: true),
                _TableHeaderCell('医保办结', numeric: true),
                _TableHeaderCell('社保覆盖', numeric: true),
                _TableHeaderCell('待处置', numeric: true),
                _TableHeaderCell('操作', centered: true),
              ],
            ),
            for (final village in villages)
              TableRow(
                children: [
                  _TableTextCell(village.villageName),
                  _TableNumberCell(village.peopleCount),
                  _TableNumberCell(village.householdCount),
                  _TableNumberCell(village.elderlyPeopleCount),
                  _TableNumberCell(village.outboundPeopleCount),
                  _TableRatioCell(
                    count: village.medicalSettledCount,
                    total: village.peopleCount,
                  ),
                  _TableRatioCell(
                    count: village.socialCoveredCount,
                    total: village.peopleCount,
                  ),
                  _TableWorkloadCell(
                    issueCount: village.issueCount,
                    medicalUnfinishedCount: village.medicalUnfinishedCount,
                  ),
                  _TableActionCell(villageId: village.villageId),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _TableHeaderCell extends StatelessWidget {
  const _TableHeaderCell(
    this.label, {
    this.numeric = false,
    this.centered = false,
  });

  final String label;
  final bool numeric;
  final bool centered;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        label,
        textAlign: centered
            ? TextAlign.center
            : numeric
            ? TextAlign.right
            : TextAlign.left,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: Theme.of(context).colorScheme.primary,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }
}

class _TableTextCell extends StatelessWidget {
  const _TableTextCell(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(text, maxLines: 1, overflow: TextOverflow.ellipsis),
    );
  }
}

class _TableNumberCell extends StatelessWidget {
  const _TableNumberCell(this.value);

  final int value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        formatCount(value),
        textAlign: TextAlign.right,
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
    );
  }
}

class _TableRatioCell extends StatelessWidget {
  const _TableRatioCell({required this.count, required this.total});

  final int count;
  final int total;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        '${formatPercent(count, total)} · ${formatCount(count)}',
        textAlign: TextAlign.right,
        style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
      ),
    );
  }
}

class _TableWorkloadCell extends StatelessWidget {
  const _TableWorkloadCell({
    required this.issueCount,
    required this.medicalUnfinishedCount,
  });

  final int issueCount;
  final int medicalUnfinishedCount;

  @override
  Widget build(BuildContext context) {
    final total = issueCount + medicalUnfinishedCount;
    final color = total > 0
        ? Theme.of(context).colorScheme.error
        : Theme.of(context).colorScheme.primary;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Text(
        '异常 ${formatCount(issueCount)} · 医保 ${formatCount(medicalUnfinishedCount)}',
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: color,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    );
  }
}

class _TableActionCell extends StatelessWidget {
  const _TableActionCell({required this.villageId});

  final String villageId;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.center,
      child: TextButton.icon(
        onPressed: () => context.go('/app/dashboard/village/$villageId'),
        icon: const Icon(Icons.chevron_right_rounded),
        label: const Text('查看'),
      ),
    );
  }
}

class _TownStatusPanel extends StatelessWidget {
  const _TownStatusPanel({required this.data});

  final TownDashboardData data;

  @override
  Widget build(BuildContext context) {
    return DashboardPanel(
      title: '数据补充',
      subtitle: '保留医保社保、居住和基础状态，辅助日常催办。',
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
