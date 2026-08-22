import '../annual/annual_models.dart';

class DashboardFilter {
  const DashboardFilter({
    required this.year,
    this.securityType = AnnualRecordOptions.defaultSecurityType,
  });

  final int year;
  final String securityType;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is DashboardFilter &&
            year == other.year &&
            securityType == other.securityType;
  }

  @override
  int get hashCode => Object.hash(year, securityType);
}

class VillageDashboardRequest {
  const VillageDashboardRequest({
    required this.villageId,
    required this.filter,
  });

  final String villageId;
  final DashboardFilter filter;

  @override
  bool operator ==(Object other) {
    return identical(this, other) ||
        other is VillageDashboardRequest &&
            villageId == other.villageId &&
            filter == other.filter;
  }

  @override
  int get hashCode => Object.hash(villageId, filter);
}

class DashboardStatusCount {
  const DashboardStatusCount({
    required this.code,
    required this.label,
    required this.count,
  });

  final String code;
  final String label;
  final int count;
}

class DashboardIssueCount {
  const DashboardIssueCount({
    required this.code,
    required this.label,
    required this.count,
  });

  final String code;
  final String label;
  final int count;
}

class DashboardFormulaMetric {
  const DashboardFormulaMetric({
    required this.code,
    required this.label,
    required this.numerator,
    required this.denominator,
    required this.formula,
    required this.basis,
    this.perMille = false,
  });

  final String code;
  final String label;
  final int numerator;
  final int denominator;
  final String formula;
  final String basis;
  final bool perMille;
}

class DashboardMetricRule {
  const DashboardMetricRule({
    required this.title,
    required this.body,
    required this.basis,
  });

  final String title;
  final String body;
  final String basis;
}

class DashboardAgeStructure {
  const DashboardAgeStructure({
    required this.segments,
    required this.metrics,
    required this.workingAge15To59Count,
    required this.elderly60PlusCount,
    required this.elderly65PlusCount,
    required this.elderly80PlusCount,
  });

  factory DashboardAgeStructure.empty() {
    return const DashboardAgeStructure(
      segments: [],
      metrics: [],
      workingAge15To59Count: 0,
      elderly60PlusCount: 0,
      elderly65PlusCount: 0,
      elderly80PlusCount: 0,
    );
  }

  final List<DashboardStatusCount> segments;
  final List<DashboardFormulaMetric> metrics;
  final int workingAge15To59Count;
  final int elderly60PlusCount;
  final int elderly65PlusCount;
  final int elderly80PlusCount;
}

class DashboardEducationData {
  const DashboardEducationData({
    required this.levelCounts,
    required this.studentCount,
    required this.dropoutOrLostMinorCount,
    required this.age15PlusCount,
    required this.compulsoryAgeChildrenCount,
    required this.enrolledCompulsoryAgeChildrenCount,
    required this.metrics,
  });

  factory DashboardEducationData.empty() {
    return const DashboardEducationData(
      levelCounts: [],
      studentCount: 0,
      dropoutOrLostMinorCount: 0,
      age15PlusCount: 0,
      compulsoryAgeChildrenCount: 0,
      enrolledCompulsoryAgeChildrenCount: 0,
      metrics: [],
    );
  }

  final List<DashboardStatusCount> levelCounts;
  final int studentCount;
  final int dropoutOrLostMinorCount;
  final int age15PlusCount;
  final int compulsoryAgeChildrenCount;
  final int enrolledCompulsoryAgeChildrenCount;
  final List<DashboardFormulaMetric> metrics;
}

class DashboardFertilityData {
  const DashboardFertilityData({
    required this.maritalCounts,
    required this.womenCount,
    required this.reproductiveAgeWomenCount,
    required this.newbornCount,
    required this.deathCount,
    required this.netGrowthCount,
    required this.metrics,
  });

  factory DashboardFertilityData.empty() {
    return const DashboardFertilityData(
      maritalCounts: [],
      womenCount: 0,
      reproductiveAgeWomenCount: 0,
      newbornCount: 0,
      deathCount: 0,
      netGrowthCount: 0,
      metrics: [],
    );
  }

  final List<DashboardStatusCount> maritalCounts;
  final int womenCount;
  final int reproductiveAgeWomenCount;
  final int newbornCount;
  final int deathCount;
  final int netGrowthCount;
  final List<DashboardFormulaMetric> metrics;
}

class DashboardLaborData {
  const DashboardLaborData({
    required this.laborCount,
    required this.farmingCount,
    required this.localNonFarmCount,
    required this.migrantWorkerCount,
    required this.returnEntrepreneurCount,
    required this.unemployedCount,
    required this.skilledTalentCount,
    required this.newProfessionalFarmerCount,
    required this.metrics,
  });

  factory DashboardLaborData.empty() {
    return const DashboardLaborData(
      laborCount: 0,
      farmingCount: 0,
      localNonFarmCount: 0,
      migrantWorkerCount: 0,
      returnEntrepreneurCount: 0,
      unemployedCount: 0,
      skilledTalentCount: 0,
      newProfessionalFarmerCount: 0,
      metrics: [],
    );
  }

  final int laborCount;
  final int farmingCount;
  final int localNonFarmCount;
  final int migrantWorkerCount;
  final int returnEntrepreneurCount;
  final int unemployedCount;
  final int skilledTalentCount;
  final int newProfessionalFarmerCount;
  final List<DashboardFormulaMetric> metrics;
}

class DashboardSpecialGroupData {
  const DashboardSpecialGroupData({
    required this.lowIncomeHouseholdCount,
    required this.lowIncomePeopleCount,
    required this.extremeSupportPeopleCount,
    required this.disabledPeopleCount,
    required this.livingAloneElderlyCount,
    required this.leftBehindChildrenCount,
    required this.veteranCount,
    required this.difficultPeopleCount,
    required this.metrics,
  });

  factory DashboardSpecialGroupData.empty() {
    return const DashboardSpecialGroupData(
      lowIncomeHouseholdCount: 0,
      lowIncomePeopleCount: 0,
      extremeSupportPeopleCount: 0,
      disabledPeopleCount: 0,
      livingAloneElderlyCount: 0,
      leftBehindChildrenCount: 0,
      veteranCount: 0,
      difficultPeopleCount: 0,
      metrics: [],
    );
  }

  final int lowIncomeHouseholdCount;
  final int lowIncomePeopleCount;
  final int extremeSupportPeopleCount;
  final int disabledPeopleCount;
  final int livingAloneElderlyCount;
  final int leftBehindChildrenCount;
  final int veteranCount;
  final int difficultPeopleCount;
  final List<DashboardFormulaMetric> metrics;
}

class TownDashboardData {
  const TownDashboardData({
    required this.year,
    required this.securityType,
    required this.townName,
    required this.villageCount,
    required this.totalPeople,
    required this.residentPeople,
    required this.normalPeople,
    required this.deceasedPeople,
    required this.malePeople,
    required this.femalePeople,
    required this.householdCount,
    required this.populationStatusCounts,
    required this.genderCounts,
    required this.ageBandCounts,
    required this.residenceStatusCounts,
    required this.employmentStatusCounts,
    required this.householdStructureCounts,
    required this.medicalStatusCounts,
    required this.socialStatusCounts,
    required this.villages,
    required this.issues,
    required this.ageStructure,
    required this.education,
    required this.fertility,
    required this.labor,
    required this.specialGroups,
  });

  factory TownDashboardData.empty(DashboardFilter filter) {
    return TownDashboardData(
      year: filter.year,
      securityType: filter.securityType,
      townName: '未打开数据包',
      villageCount: 0,
      totalPeople: 0,
      residentPeople: 0,
      normalPeople: 0,
      deceasedPeople: 0,
      malePeople: 0,
      femalePeople: 0,
      householdCount: 0,
      populationStatusCounts: const [],
      genderCounts: const [],
      ageBandCounts: const [],
      residenceStatusCounts: const [],
      employmentStatusCounts: const [],
      householdStructureCounts: const [],
      medicalStatusCounts: const [],
      socialStatusCounts: const [],
      villages: const [],
      issues: const [],
      ageStructure: DashboardAgeStructure.empty(),
      education: DashboardEducationData.empty(),
      fertility: DashboardFertilityData.empty(),
      labor: DashboardLaborData.empty(),
      specialGroups: DashboardSpecialGroupData.empty(),
    );
  }

  final int year;
  final String securityType;
  final String townName;
  final int villageCount;
  final int totalPeople;
  final int residentPeople;
  final int normalPeople;
  final int deceasedPeople;
  final int malePeople;
  final int femalePeople;
  final int householdCount;
  final List<DashboardStatusCount> populationStatusCounts;
  final List<DashboardStatusCount> genderCounts;
  final List<DashboardStatusCount> ageBandCounts;
  final List<DashboardStatusCount> residenceStatusCounts;
  final List<DashboardStatusCount> employmentStatusCounts;
  final List<DashboardStatusCount> householdStructureCounts;
  final List<DashboardStatusCount> medicalStatusCounts;
  final List<DashboardStatusCount> socialStatusCounts;
  final List<VillageDashboardSummary> villages;
  final List<DashboardIssueCount> issues;
  final DashboardAgeStructure ageStructure;
  final DashboardEducationData education;
  final DashboardFertilityData fertility;
  final DashboardLaborData labor;
  final DashboardSpecialGroupData specialGroups;

  int get totalIssueCount => issues.fold(0, (sum, issue) => sum + issue.count);

  int get medicalPaidCount => _statusCount(medicalStatusCounts, 'paid');

  int get medicalUnfinishedCount =>
      _statusCountSum(medicalStatusCounts, _medicalUnfinishedStatuses);

  int get medicalSettledCount =>
      _remainingCount(totalPeople, medicalUnfinishedCount);

  int get socialCoveredCount =>
      _statusCountSum(socialStatusCounts, _socialCoveredStatuses);

  int get socialUncoveredCount =>
      _remainingCount(totalPeople, socialCoveredCount);

  int get elderlyPeopleCount => ageStructure.elderly60PlusCount;

  int get outboundPeopleCount =>
      _statusCountSum(residenceStatusCounts, _outboundResidenceStatuses);

  int get activeWorkerCount => labor.laborCount;
}

class VillageDashboardData {
  const VillageDashboardData({
    required this.year,
    required this.securityType,
    required this.villageId,
    required this.villageName,
    required this.totalPeople,
    required this.residentPeople,
    required this.normalPeople,
    required this.deceasedPeople,
    required this.malePeople,
    required this.femalePeople,
    required this.householdCount,
    required this.populationStatusCounts,
    required this.genderCounts,
    required this.ageBandCounts,
    required this.residenceStatusCounts,
    required this.employmentStatusCounts,
    required this.householdStructureCounts,
    required this.medicalStatusCounts,
    required this.socialStatusCounts,
    required this.issues,
    required this.ageStructure,
    required this.education,
    required this.fertility,
    required this.labor,
    required this.specialGroups,
  });

  final int year;
  final String securityType;
  final String villageId;
  final String villageName;
  final int totalPeople;
  final int residentPeople;
  final int normalPeople;
  final int deceasedPeople;
  final int malePeople;
  final int femalePeople;
  final int householdCount;
  final List<DashboardStatusCount> populationStatusCounts;
  final List<DashboardStatusCount> genderCounts;
  final List<DashboardStatusCount> ageBandCounts;
  final List<DashboardStatusCount> residenceStatusCounts;
  final List<DashboardStatusCount> employmentStatusCounts;
  final List<DashboardStatusCount> householdStructureCounts;
  final List<DashboardStatusCount> medicalStatusCounts;
  final List<DashboardStatusCount> socialStatusCounts;
  final List<DashboardIssueCount> issues;
  final DashboardAgeStructure ageStructure;
  final DashboardEducationData education;
  final DashboardFertilityData fertility;
  final DashboardLaborData labor;
  final DashboardSpecialGroupData specialGroups;

  int get totalIssueCount => issues.fold(0, (sum, issue) => sum + issue.count);

  int get medicalPaidCount => _statusCount(medicalStatusCounts, 'paid');

  int get medicalUnfinishedCount =>
      _statusCountSum(medicalStatusCounts, _medicalUnfinishedStatuses);

  int get medicalSettledCount =>
      _remainingCount(totalPeople, medicalUnfinishedCount);

  int get socialCoveredCount =>
      _statusCountSum(socialStatusCounts, _socialCoveredStatuses);

  int get socialUncoveredCount =>
      _remainingCount(totalPeople, socialCoveredCount);

  int get elderlyPeopleCount => ageStructure.elderly60PlusCount;

  int get outboundPeopleCount =>
      _statusCountSum(residenceStatusCounts, _outboundResidenceStatuses);

  int get activeWorkerCount => labor.laborCount;
}

class VillageDashboardSummary {
  const VillageDashboardSummary({
    required this.villageId,
    required this.villageName,
    required this.peopleCount,
    required this.householdCount,
    required this.elderlyPeopleCount,
    required this.outboundPeopleCount,
    required this.medicalPaidCount,
    required this.medicalUnfinishedCount,
    required this.socialCoveredCount,
    required this.issueCount,
  });

  final String villageId;
  final String villageName;
  final int peopleCount;
  final int householdCount;
  final int elderlyPeopleCount;
  final int outboundPeopleCount;
  final int medicalPaidCount;
  final int medicalUnfinishedCount;
  final int socialCoveredCount;
  final int issueCount;

  int get medicalSettledCount =>
      _remainingCount(peopleCount, medicalUnfinishedCount);

  int get socialUncoveredCount =>
      _remainingCount(peopleCount, socialCoveredCount);

  int get workloadCount => issueCount + medicalUnfinishedCount;
}

const _medicalUnfinishedStatuses = {'unpaid', 'pending', 'not_recorded'};

const _socialCoveredStatuses = {
  'active',
  'paid',
  'remote_paid',
  'retired',
  'exempt',
  'not_required',
};

const _outboundResidenceStatuses = {'temporary_out', 'long_term_out'};

int _statusCount(List<DashboardStatusCount> counts, String code) {
  for (final item in counts) {
    if (item.code == code) return item.count;
  }
  return 0;
}

int _statusCountSum(List<DashboardStatusCount> counts, Set<String> codes) {
  return counts
      .where((item) => codes.contains(item.code))
      .fold(0, (sum, item) => sum + item.count);
}

int _remainingCount(int total, int completed) {
  final remaining = total - completed;
  return remaining < 0 ? 0 : remaining;
}
