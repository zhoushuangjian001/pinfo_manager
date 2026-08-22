import 'person_age.dart';

class PersonQuickFillResult {
  const PersonQuickFillResult({
    this.name,
    this.gender,
    this.ethnicity,
    this.birthDate,
    this.address,
    this.idCardNo,
  });

  final String? name;
  final String? gender;
  final String? ethnicity;
  final String? birthDate;
  final String? address;
  final String? idCardNo;

  bool get isEmpty => populatedFields.isEmpty;

  List<String> get populatedFields => [
    if (name != null) '姓名',
    if (gender != null) '性别',
    if (ethnicity != null) '民族',
    if (birthDate != null) '出生日期',
    if (address != null) '住址',
    if (idCardNo != null) '身份证号',
  ];
}

class PersonQuickFillParser {
  const PersonQuickFillParser._();

  static const _labels = <(_QuickFillField, String)>[
    (_QuickFillField.idCardNo, '公民身份号码'),
    (_QuickFillField.idCardNo, '公民身份证号码'),
    (_QuickFillField.idCardNo, '身份证号码'),
    (_QuickFillField.idCardNo, '身份证号'),
    (_QuickFillField.birthDate, '出生日期'),
    (_QuickFillField.birthDate, '出生'),
    (_QuickFillField.address, '户籍地址'),
    (_QuickFillField.address, '住址'),
    (_QuickFillField.address, '地址'),
    (_QuickFillField.ethnicity, '民族'),
    (_QuickFillField.gender, '性别'),
    (_QuickFillField.name, '姓名'),
  ];

  static PersonQuickFillResult parse(String source) {
    final values = <_QuickFillField, List<String>>{};
    _QuickFillField? currentField;
    final lines = source.replaceAll('\r', '\n').split('\n');

    for (final rawLine in lines) {
      final line = rawLine.trim();
      if (line.isEmpty) continue;

      final labeledValue = _readLabeledValue(line);
      if (labeledValue != null) {
        currentField = labeledValue.field;
        if (labeledValue.value.isNotEmpty) {
          values.putIfAbsent(currentField, () => []).add(labeledValue.value);
        }
        continue;
      }

      if (currentField != null) {
        values.putIfAbsent(currentField, () => []).add(line);
      }
    }

    final idCardNo = _normalizeIdCard(
      _joined(values[_QuickFillField.idCardNo]),
    );
    final explicitBirthDate = _normalizeDate(
      _joined(values[_QuickFillField.birthDate]),
    );
    final derivedBirthDate = PersonAgeRules.birthDateFromIdCard(idCardNo);
    final explicitGender = _normalizeGender(
      _joined(values[_QuickFillField.gender]),
    );

    return PersonQuickFillResult(
      name: _normalizeName(_joined(values[_QuickFillField.name])),
      gender: explicitGender ?? _genderFromIdCard(idCardNo),
      ethnicity: _normalizeEthnicity(
        _joined(values[_QuickFillField.ethnicity]),
      ),
      birthDate: explicitBirthDate ?? derivedBirthDate,
      address: _normalizeAddress(values[_QuickFillField.address]),
      idCardNo: idCardNo,
    );
  }

  static _LabeledValue? _readLabeledValue(String line) {
    for (final (field, label) in _labels) {
      if (!line.startsWith(label)) continue;
      final remainder = line.substring(label.length);
      if (remainder.isNotEmpty &&
          RegExp(r'^[\u4e00-\u9fff]$').hasMatch(remainder[0]) &&
          field == _QuickFillField.birthDate) {
        continue;
      }
      return _LabeledValue(
        field,
        remainder.replaceFirst(RegExp(r'^\s*[:：]\s*'), '').trim(),
      );
    }
    return null;
  }

  static String? _joined(List<String>? parts) {
    if (parts == null || parts.isEmpty) return null;
    final value = parts.join().trim();
    return value.isEmpty ? null : value;
  }

  static String? _normalizeName(String? value) {
    final normalized = value?.replaceAll(RegExp(r'\s+'), '').trim();
    return normalized == null || normalized.isEmpty ? null : normalized;
  }

  static String? _normalizeGender(String? value) {
    if (value == null) return null;
    if (value.contains('女')) return '女';
    if (value.contains('男')) return '男';
    if (value.contains('未知')) return '未知';
    return null;
  }

  static String? _normalizeEthnicity(String? value) {
    var normalized = value?.replaceAll(RegExp(r'\s+'), '').trim();
    if (normalized == null || normalized.isEmpty) return null;
    normalized = normalized.replaceFirst(RegExp(r'^\u6c11\u65cf'), '');
    if (normalized.isEmpty) return null;
    return normalized.endsWith('族') ? normalized : '$normalized族';
  }

  static String? _normalizeDate(String? value) {
    if (value == null) return null;
    final match = RegExp(
      r'(\d{4})\s*(?:\u5e74|[-./])\s*(\d{1,2})\s*(?:\u6708|[-./])\s*(\d{1,2})\s*\u65e5?',
    ).firstMatch(value);
    if (match == null) return null;
    final year = int.parse(match.group(1)!);
    final month = int.parse(match.group(2)!);
    final day = int.parse(match.group(3)!);
    final candidate =
        '${year.toString().padLeft(4, '0')}-'
        '${month.toString().padLeft(2, '0')}-'
        '${day.toString().padLeft(2, '0')}';
    return PersonAgeRules.parseIsoDate(candidate) == null ? null : candidate;
  }

  static String? _normalizeAddress(List<String>? parts) {
    if (parts == null || parts.isEmpty) return null;
    final value = parts
        .map((part) => part.replaceAll(RegExp(r'\s+'), ''))
        .join()
        .trim();
    return value.isEmpty ? null : value;
  }

  static String? _normalizeIdCard(String? value) {
    if (value == null) return null;
    final normalized = value.replaceAll(RegExp(r'[\s-]+'), '').toUpperCase();
    final match = RegExp(r'\d{17}[\dX]|\d{15}').firstMatch(normalized);
    return match?.group(0);
  }

  static String? _genderFromIdCard(String? idCardNo) {
    if (idCardNo == null) return null;
    final sequenceIndex = idCardNo.length == 18
        ? 16
        : idCardNo.length == 15
        ? 14
        : null;
    if (sequenceIndex == null) return null;
    final sequenceDigit = int.tryParse(idCardNo[sequenceIndex]);
    if (sequenceDigit == null) return null;
    return sequenceDigit.isEven ? '女' : '男';
  }
}

enum _QuickFillField { name, gender, ethnicity, birthDate, address, idCardNo }

class _LabeledValue {
  const _LabeledValue(this.field, this.value);

  final _QuickFillField field;
  final String value;
}
