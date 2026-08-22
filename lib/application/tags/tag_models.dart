class TagItem {
  const TagItem({
    required this.id,
    required this.name,
    required this.category,
    required this.tagType,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
    required this.objectVersion,
  });

  final String id;
  final String name;
  final String category;
  final String tagType;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  final int objectVersion;
}

class PersonTagAssignment {
  const PersonTagAssignment({
    required this.id,
    required this.tagId,
    required this.name,
    required this.category,
    required this.tagType,
    required this.status,
    required this.assignedAt,
    this.year,
  });

  final String id;
  final String tagId;
  final String name;
  final String category;
  final String tagType;
  final String status;
  final DateTime assignedAt;
  final int? year;
}

class CreateTagInput {
  const CreateTagInput({
    required this.name,
    this.category = TagOptions.defaultCategory,
    this.tagType = TagOptions.manualType,
  });

  final String name;
  final String category;
  final String tagType;
}

class AssignPersonTagInput {
  const AssignPersonTagInput({
    required this.personId,
    required this.tagId,
    this.year,
  });

  final String personId;
  final String tagId;
  final int? year;
}

class TagOptions {
  const TagOptions._();

  static const defaultCategory = '人员标签';
  static const manualType = 'manual';

  static const categories = [
    defaultCategory,
    '重点人群',
    '保障标签',
    '就业标签',
    '服务标签',
    '自定义',
  ];
}
