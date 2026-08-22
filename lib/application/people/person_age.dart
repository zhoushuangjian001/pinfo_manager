enum PersonAgeIssue {
  missingIdCard,
  invalidIdCard,
  missingBirthDate,
  invalidBirthDate,
  futureBirthDate,
  ageOutOfRange,
  missingDeathDate,
  invalidDeathDate,
  deathBeforeBirth,
}

class PersonAgeEvaluation {
  const PersonAgeEvaluation.valid(
    this.age, {
    this.needsSourceCorrection = false,
  }) : issue = null;

  const PersonAgeEvaluation.invalid(this.issue)
    : age = null,
      needsSourceCorrection = false;

  final int? age;
  final PersonAgeIssue? issue;
  final bool needsSourceCorrection;

  bool get isValid => age != null;
  bool get isMissing =>
      issue == PersonAgeIssue.missingIdCard ||
      issue == PersonAgeIssue.missingBirthDate;
  String get displayText => isValid
      ? '$age 岁'
      : isMissing
      ? '未登记'
      : '年龄异常';
}

class PersonAgeRules {
  const PersonAgeRules._();

  static const maxAge = 150;
  static final RegExp _isoDatePattern = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');
  static const _deceasedStatuses = {'死亡', 'dead', 'death', 'deceased'};

  static PersonAgeEvaluation evaluate({
    required String? birthDate,
    String? idCardNo,
    String? deathDate,
    String? populationStatus,
    DateTime? today,
  }) {
    final currentDate = dateOnly(today ?? DateTime.now());
    var referenceDate = currentDate;
    final deceased = isDeceased(populationStatus);
    if (deceased) {
      final normalizedDeathDate = deathDate?.trim();
      if (normalizedDeathDate == null || normalizedDeathDate.isEmpty) {
        return const PersonAgeEvaluation.invalid(
          PersonAgeIssue.missingDeathDate,
        );
      }
      final death = parseIsoDate(normalizedDeathDate);
      if (death == null || death.isAfter(currentDate)) {
        return const PersonAgeEvaluation.invalid(
          PersonAgeIssue.invalidDeathDate,
        );
      }
      referenceDate = death;
    }

    final normalizedIdCard = (idCardNo ?? '')
        .replaceAll(RegExp(r'[\s-]'), '')
        .toUpperCase();
    if (normalizedIdCard.isEmpty) {
      return const PersonAgeEvaluation.invalid(PersonAgeIssue.missingIdCard);
    }
    if (!isValidIdCard(normalizedIdCard, today: referenceDate)) {
      return const PersonAgeEvaluation.invalid(PersonAgeIssue.invalidIdCard);
    }

    final idCardBirthText = birthDateFromIdCard(
      normalizedIdCard,
      today: referenceDate,
    )!;
    final idCardBirth = parseIsoDate(idCardBirthText)!;
    final normalizedBirthDate = birthDate?.trim();
    return PersonAgeEvaluation.valid(
      completedYears(idCardBirth, referenceDate),
      needsSourceCorrection: normalizedBirthDate != idCardBirthText,
    );
  }

  static String? validationError(
    String? value, {
    String? idCardNo,
    DateTime? referenceDate,
  }) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    final birth = parseIsoDate(normalized);
    if (birth == null) return '出生日期格式应为 YYYY-MM-DD';

    final reference = dateOnly(referenceDate ?? DateTime.now());
    if (birth.isAfter(reference)) return '出生日期不能晚于年龄基准日';
    final age = completedYears(birth, reference);
    if (age < 0 || age > maxAge) return '出生日期对应年龄必须在 0 至 150 岁之间';

    final idCardBirthDate = birthDateFromIdCard(idCardNo);
    if (idCardBirthDate != null && idCardBirthDate != normalized) {
      return '出生日期与身份证号中的出生日期不一致';
    }
    return null;
  }

  static DateTime? parseIsoDate(String? value) {
    final normalized = value?.trim();
    if (normalized == null || normalized.isEmpty) return null;
    final match = _isoDatePattern.firstMatch(normalized);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    if (year < 1 || month < 1 || month > 12 || day < 1 || day > 31) {
      return null;
    }
    final parsed = DateTime(year, month, day);
    if (parsed.year != year || parsed.month != month || parsed.day != day) {
      return null;
    }
    return parsed;
  }

  static String? birthDateFromIdCard(String? value, {DateTime? today}) {
    final normalized = (value ?? '')
        .replaceAll(RegExp(r'[\s-]'), '')
        .toUpperCase();
    final String dateDigits;
    if (RegExp(r'^\d{17}[\dX]$').hasMatch(normalized)) {
      dateDigits = normalized.substring(6, 14);
    } else if (RegExp(r'^\d{15}$').hasMatch(normalized)) {
      dateDigits = '19${normalized.substring(6, 12)}';
    } else {
      return null;
    }

    final isoDate =
        '${dateDigits.substring(0, 4)}-'
        '${dateDigits.substring(4, 6)}-'
        '${dateDigits.substring(6, 8)}';
    final birth = parseIsoDate(isoDate);
    if (birth == null) return null;
    final reference = dateOnly(today ?? DateTime.now());
    final age = completedYears(birth, reference);
    if (birth.isAfter(reference) || age < 0 || age > maxAge) return null;
    return isoDate;
  }

  static bool isValidIdCard(String? value, {DateTime? today}) {
    final normalized = (value ?? '')
        .replaceAll(RegExp(r'[\s-]'), '')
        .toUpperCase();
    final is18Digit = RegExp(r'^\d{17}[\dX]$').hasMatch(normalized);
    final is15Digit = RegExp(r'^\d{15}$').hasMatch(normalized);
    if (!is18Digit && !is15Digit) return false;

    const validProvinceCodes = {
      '11',
      '12',
      '13',
      '14',
      '15',
      '21',
      '22',
      '23',
      '31',
      '32',
      '33',
      '34',
      '35',
      '36',
      '37',
      '41',
      '42',
      '43',
      '44',
      '45',
      '46',
      '50',
      '51',
      '52',
      '53',
      '54',
      '61',
      '62',
      '63',
      '64',
      '65',
      '71',
      '81',
      '82',
    };
    if (!validProvinceCodes.contains(normalized.substring(0, 2)) ||
        normalized.substring(0, 6) == '000000' ||
        birthDateFromIdCard(normalized, today: today) == null) {
      return false;
    }

    final sequenceCode = is18Digit
        ? normalized.substring(14, 17)
        : normalized.substring(12, 15);
    if (sequenceCode == '000') return false;
    if (!is18Digit) return true;

    const weights = [7, 9, 10, 5, 8, 4, 2, 1, 6, 3, 7, 9, 10, 5, 8, 4, 2];
    const checkCodes = ['1', '0', 'X', '9', '8', '7', '6', '5', '4', '3', '2'];
    var sum = 0;
    for (var index = 0; index < 17; index += 1) {
      sum += int.parse(normalized[index]) * weights[index];
    }
    return normalized[17] == checkCodes[sum % 11];
  }

  static int completedYears(DateTime birthDate, DateTime referenceDate) {
    var age = referenceDate.year - birthDate.year;
    if (referenceDate.month < birthDate.month ||
        (referenceDate.month == birthDate.month &&
            referenceDate.day < birthDate.day)) {
      age -= 1;
    }
    return age;
  }

  static DateTime subtractYears(DateTime date, int years) {
    final targetYear = date.year - years;
    final lastDay = DateTime(targetYear, date.month + 1, 0).day;
    return DateTime(targetYear, date.month, date.day.clamp(1, lastDay));
  }

  static DateTime dateOnly(DateTime value) {
    return DateTime(value.year, value.month, value.day);
  }

  static String isoDate(DateTime date) {
    return '${date.year.toString().padLeft(4, '0')}-'
        '${date.month.toString().padLeft(2, '0')}-'
        '${date.day.toString().padLeft(2, '0')}';
  }

  static bool isDeceased(String? status) {
    return _deceasedStatuses.contains(status?.trim());
  }
}
