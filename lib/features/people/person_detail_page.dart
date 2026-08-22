import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:camera/camera.dart' as desktop_camera;
import 'package:camera_macos/camera_macos.dart' as macos_camera;
import 'package:crop_your_image/crop_your_image.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:path_provider/path_provider.dart';

import '../../app/session/package_session.dart';
import '../../application/annual/annual_models.dart';
import '../../application/annual/annual_service.dart';
import '../../application/attachments/attachment_models.dart';
import '../../application/attachments/attachment_service.dart';
import '../../application/households/household_models.dart';
import '../../application/households/household_service.dart';
import '../../application/people/person_age.dart';
import '../../application/people/person_models.dart';
import '../../application/people/person_options.dart';
import '../../application/people/person_quick_fill_parser.dart';
import '../../application/people/people_service.dart';
import '../../application/tags/tag_models.dart';
import '../../application/tags/tag_service.dart';
import '../shared/app_notifications.dart';
import '../shared/page_layout/workbench_page_scaffold.dart';
import '../annual/annual_edit_dialog.dart';

class PersonDetailPage extends ConsumerWidget {
  const PersonDetailPage({
    super.key,
    this.personId,
    this.isNew = false,
    this.isEditing = false,
  });

  final String? personId;
  final bool isNew;
  final bool isEditing;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final writeContext = ref.watch(currentWriteContextProvider);
    if (writeContext == null) {
      return const _PersonScaffold(
        title: '人员档案',
        child: ListTile(
          leading: Icon(Icons.lock_outline_rounded),
          title: Text('请先打开并登录数据包'),
        ),
      );
    }

    if (isNew) {
      return const _PersonForm();
    }

    final id = personId;
    if (id == null || id.isEmpty) {
      return const _PersonScaffold(
        title: '人员档案',
        child: ListTile(title: Text('未指定人员 ID')),
      );
    }

    final detail = ref.watch(personDetailProvider(id));
    return detail.when(
      data: (person) {
        if (person == null) {
          return const _PersonScaffold(
            title: '人员档案',
            child: ListTile(title: Text('人员不存在或已删除')),
          );
        }
        if (isEditing) {
          return _PersonForm(initial: person);
        }
        return _PersonScaffold(
          title: '个人档案',
          actions: [
            if (person.householdId == null) ...[
              WorkbenchPageAction.secondary(
                onPressed: () => _showJoinHouseholdDialog(context, ref, person),
                icon: Icons.home_work_outlined,
                label: '加入家庭',
              ),
            ],
            WorkbenchPageAction.secondary(
              onPressed: () => context.go('/app/people/${person.id}/edit'),
              icon: Icons.edit_rounded,
              label: '编辑档案',
            ),
            WorkbenchPageAction.icon(
              onPressed: () => _deletePerson(context, ref, person.id),
              icon: Icons.delete_outline_rounded,
              tooltip: '删除档案',
            ),
          ],
          child: _PersonProfileView(person: person),
        );
      },
      loading: () => const _PersonScaffold(
        title: '人员档案',
        child: Center(child: CircularProgressIndicator()),
      ),
      error: (error, stackTrace) => _PersonScaffold(
        title: '人员档案',
        child: ListTile(
          leading: const Icon(Icons.error_outline_rounded),
          title: const Text('人员档案加载失败'),
          subtitle: Text('$error'),
        ),
      ),
    );
  }

  Future<void> _deletePerson(
    BuildContext context,
    WidgetRef ref,
    String personId,
  ) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: Icon(
          Icons.delete_outline_rounded,
          color: Theme.of(context).colorScheme.error,
        ),
        title: const Text('删除个人档案？'),
        content: const Text('档案将从人员列表移除，同时结束当前家庭成员关系。该操作会保留审计记录。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('取消'),
          ),
          FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(true),
            icon: const Icon(Icons.delete_outline_rounded),
            label: const Text('确认删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref
          .read(peopleServiceProvider)
          .softDeletePerson(writeContext, personId);
      ref.invalidate(peopleListProvider);
      if (context.mounted) context.go('/app/people');
    } catch (error) {
      AppNotifications.error('档案删除失败：$error');
    }
  }

  Future<void> _showJoinHouseholdDialog(
    BuildContext context,
    WidgetRef ref,
    PersonDetail person,
  ) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _JoinHouseholdDialog(person: person),
    );
  }
}

class _PersonForm extends ConsumerStatefulWidget {
  const _PersonForm({this.initial});

  final PersonDetail? initial;

  @override
  ConsumerState<_PersonForm> createState() => _PersonFormState();
}

class _PersonFormState extends ConsumerState<_PersonForm> {
  final _nameFieldKey = GlobalKey();
  final _idCardFieldKey = GlobalKey();
  final _birthDateFieldKey = GlobalKey();
  final _deathDateFieldKey = GlobalKey();
  final _ethnicityFieldKey = GlobalKey();
  final _villageFieldKey = GlobalKey();
  final _registeredAddressFieldKey = GlobalKey();
  final _currentAddressFieldKey = GlobalKey();
  final _contactPhoneFieldKey = GlobalKey();
  late final TextEditingController _nameController;
  late final TextEditingController _formerNameController;
  late final TextEditingController _idCardController;
  late final TextEditingController _birthDateController;
  late final TextEditingController _ethnicityController;
  late final TextEditingController _politicalStatusController;
  late final TextEditingController _registeredAddressController;
  late final TextEditingController _currentAddressController;
  late final TextEditingController _contactPhoneController;
  late final TextEditingController _schoolNameController;
  late final TextEditingController _schoolGradeController;
  late final TextEditingController _deathDateController;
  late final TextEditingController _remarkController;

  String _gender = '男';
  String _populationStatus = 'normal';
  String _residenceStatus = 'resident_village';
  String _employmentStatus = 'unknown';
  String _educationLevel = 'unknown';
  String _schoolStatus = 'unknown';
  String _schoolStage = 'unknown';
  String _maritalStatus = 'unknown';
  String _workAbilityStatus = 'able';
  String _laborSkillType = 'none';
  String _disabilityLevel = 'none';
  String _disabilityType = 'none';
  bool _isReturnEntrepreneur = false;
  bool _isNewProfessionalFarmer = false;
  bool _receivesDibao = false;
  bool _receivesExtremePovertySupport = false;
  String _civilAssistanceType = 'none';
  String? _specificIdentity = 'none';

  String get _normalizedSpecificIdentity =>
      PersonOptions.normalizeSpecificIdentity(_specificIdentity);
  String? _villageId;
  String? _selectedPhotoPath;
  String? _temporaryPhotoPath;
  String? _photoError;
  Future<Uint8List>? _existingPhotoBytes;
  bool _removePhoto = false;
  String? _nameError;
  String? _idCardError;
  String? _birthDateError;
  String? _deathDateError;
  String? _ethnicityError;
  String? _villageError;
  String? _registeredAddressError;
  String? _currentAddressError;
  String? _contactPhoneError;
  String? _error;
  var _isSaving = false;

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _nameController = TextEditingController(text: initial?.name ?? '');
    _formerNameController = TextEditingController(
      text: initial?.formerName ?? '',
    );
    _idCardController = TextEditingController(text: initial?.idCardNo ?? '');
    _birthDateController = TextEditingController(
      text: initial?.birthDate ?? '',
    );
    _ethnicityController = TextEditingController(
      text: initial?.ethnicity ?? '',
    );
    _politicalStatusController = TextEditingController(
      text: initial?.politicalStatus ?? '',
    );
    _registeredAddressController = TextEditingController(
      text: initial?.registeredAddress ?? '',
    );
    _currentAddressController = TextEditingController(
      text: initial?.currentAddress ?? '',
    );
    _contactPhoneController = TextEditingController(
      text: initial?.contactPhone ?? '',
    );
    _schoolNameController = TextEditingController(
      text: initial?.schoolName ?? '',
    );
    _schoolGradeController = TextEditingController(
      text: initial?.schoolGrade ?? '',
    );
    _deathDateController = TextEditingController(
      text: initial?.deathDate ?? '',
    );
    _remarkController = TextEditingController(text: initial?.remark ?? '');
    _gender = initial?.gender ?? '男';
    _populationStatus = _formPopulationStatus(initial?.populationStatus);
    _residenceStatus = _formResidenceStatus(initial?.residenceStatus);
    _employmentStatus = _formEmploymentStatus(initial?.employmentStatus);
    _educationLevel = _formEducationLevel(initial?.educationLevel);
    _schoolStatus = _formSchoolStatus(initial?.schoolStatus);
    _schoolStage = _formSchoolStage(initial?.schoolStage);
    _maritalStatus = _formMaritalStatus(initial?.maritalStatus);
    _workAbilityStatus = _formWorkAbilityStatus(initial?.workAbilityStatus);
    _laborSkillType = _formLaborSkillType(initial?.laborSkillType);
    _disabilityLevel = _formDisabilityLevel(initial?.disabilityLevel);
    _disabilityType = _formDisabilityType(initial?.disabilityType);
    _isReturnEntrepreneur = initial?.isReturnEntrepreneur ?? false;
    _isNewProfessionalFarmer = initial?.isNewProfessionalFarmer ?? false;
    _receivesDibao = initial?.receivesDibao ?? false;
    _receivesExtremePovertySupport =
        initial?.receivesExtremePovertySupport ?? false;
    _civilAssistanceType = PersonOptions.normalizeCivilAssistanceType(
      initial?.civilAssistanceType,
    );
    if (_civilAssistanceType == 'none') {
      _civilAssistanceType = _receivesExtremePovertySupport
          ? 'extreme_poverty_support'
          : _receivesDibao
          ? 'dibao'
          : 'none';
    }
    _receivesDibao = _civilAssistanceType == 'dibao';
    _receivesExtremePovertySupport =
        _civilAssistanceType == 'extreme_poverty_support';
    _specificIdentity = PersonOptions.normalizeSpecificIdentity(
      initial?.specificIdentity,
    );
    if (_specificIdentity == 'none' && (initial?.isLeftBehindChild ?? false)) {
      _specificIdentity = 'left_behind_child';
    } else if (_specificIdentity == 'none' && (initial?.isVeteran ?? false)) {
      _specificIdentity = 'veteran';
    }
    _villageId = initial?.villageId;
    final photoAttachmentId = initial?.photoAttachmentId;
    final writeContext = ref.read(currentWriteContextProvider);
    final packagePath = ref.read(packageSessionControllerProvider).packagePath;
    if (photoAttachmentId != null &&
        writeContext != null &&
        packagePath != null) {
      _existingPhotoBytes = ref
          .read(attachmentServiceProvider)
          .readAttachmentBytes(
            writeContext,
            packageDirectory: Directory(packagePath),
            attachmentId: photoAttachmentId,
          );
    }
  }

  @override
  void dispose() {
    unawaited(_deleteTemporaryPhoto(_temporaryPhotoPath));
    _nameController.dispose();
    _formerNameController.dispose();
    _idCardController.dispose();
    _birthDateController.dispose();
    _ethnicityController.dispose();
    _politicalStatusController.dispose();
    _registeredAddressController.dispose();
    _currentAddressController.dispose();
    _contactPhoneController.dispose();
    _schoolNameController.dispose();
    _schoolGradeController.dispose();
    _deathDateController.dispose();
    _remarkController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final villages = ref.watch(villageOptionsProvider);
    final initial = widget.initial;
    final isCreate = initial == null;
    final formReady = villages.hasValue && !_isSaving;
    final status = _isSaving
        ? '正在保存'
        : villages.isLoading
        ? '正在加载'
        : villages.hasError
        ? '加载失败'
        : '尚未保存';
    final statusIcon = _isSaving || villages.isLoading
        ? Icons.sync_rounded
        : villages.hasError
        ? Icons.error_outline_rounded
        : Icons.edit_note_rounded;
    final backLocation = initial == null
        ? '/app/people'
        : '/app/people/${initial.id}';
    final content = villages.when(
      data: (items) {
        _villageId ??= items.isEmpty ? null : items.first.id;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _FormRequirementLegend(),
            const SizedBox(height: 10),
            if (isCreate) ...[
              _PersonQuickFillPanel(
                enabled: !_isSaving,
                onApply: _applyQuickFill,
              ),
              const SizedBox(height: 14),
            ],
            _PersonFormSection(
              title: '基础身份',
              subtitle: '登记姓名、证件和身份属性',
              icon: Icons.badge_outlined,
              child: _IdentityPhotoLayout(
                photo: _PersonPhotoPicker(
                  selectedPhotoPath: _selectedPhotoPath,
                  existingPhotoBytes: _removePhoto ? null : _existingPhotoBytes,
                  errorMessage: _photoError,
                  enabled: !_isSaving,
                  onPick: _pickPhoto,
                  onTakePhoto: _takePhoto,
                  onRemove: _hasPhoto ? _removeSelectedPhoto : null,
                ),
                fields: [
                  KeyedSubtree(
                    key: _nameFieldKey,
                    child: TextField(
                      controller: _nameController,
                      style: _personFormValueStyle(context),
                      onChanged: (_) {
                        if (_nameError != null) {
                          setState(() => _nameError = null);
                        }
                      },
                      decoration: _fieldDecoration(
                        '姓名',
                        isRequired: true,
                        errorText: _nameError,
                      ),
                    ),
                  ),
                  TextField(
                    controller: _formerNameController,
                    style: _personFormValueStyle(context),
                    decoration: _fieldDecoration('曾用名'),
                  ),
                  _BoundedDropdownField<String>(
                    label: '性别',
                    isRequired: true,
                    value: _gender,
                    options: [
                      for (final option in PersonOptions.genders)
                        _SelectOption(value: option.code, label: option.label),
                    ],
                    onChanged: (value) =>
                        setState(() => _gender = value ?? '男'),
                  ),
                  KeyedSubtree(
                    key: _idCardFieldKey,
                    child: TextField(
                      controller: _idCardController,
                      style: _personFormValueStyle(context),
                      onChanged: (_) {
                        final derivedBirthDate =
                            PersonAgeRules.birthDateFromIdCard(
                              _idCardController.text,
                            );
                        if (derivedBirthDate != null) {
                          _birthDateController.text = derivedBirthDate;
                        }
                        if (_idCardError != null || _birthDateError != null) {
                          setState(() {
                            _idCardError = null;
                            _birthDateError = null;
                          });
                        }
                      },
                      decoration: _fieldDecoration(
                        '身份证号',
                        isRequired: true,
                        errorText: _idCardError,
                      ),
                    ),
                  ),
                  KeyedSubtree(
                    key: _birthDateFieldKey,
                    child: TextField(
                      controller: _birthDateController,
                      keyboardType: TextInputType.datetime,
                      style: _personFormValueStyle(context),
                      onChanged: (_) {
                        if (_birthDateError != null) {
                          setState(() => _birthDateError = null);
                        }
                      },
                      decoration: _fieldDecoration(
                        '出生日期',
                        hintText: 'YYYY-MM-DD',
                        errorText: _birthDateError,
                        suffixIcon: IconButton(
                          tooltip: '选择出生日期',
                          iconSize: 18,
                          onPressed: _isSaving ? null : _pickBirthDate,
                          icon: const Icon(Icons.calendar_today_outlined),
                        ),
                      ),
                    ),
                  ),
                  KeyedSubtree(
                    key: _ethnicityFieldKey,
                    child: _TextOptionDropdown(
                      controller: _ethnicityController,
                      options: PersonOptions.ethnicityOptions,
                      label: '民族',
                      isRequired: true,
                      errorText: _ethnicityError,
                      onChanged: (_) {
                        if (_ethnicityError != null) {
                          setState(() => _ethnicityError = null);
                        }
                      },
                    ),
                  ),
                  _PersonOptionDropdown(
                    label: '文化程度',
                    value: _educationLevel,
                    options: PersonOptions.educationLevels,
                    onChanged: (value) =>
                        setState(() => _educationLevel = value ?? 'unknown'),
                  ),
                  _PersonOptionDropdown(
                    label: '婚姻状况',
                    value: _maritalStatus,
                    options: PersonOptions.maritalStatuses,
                    onChanged: (value) =>
                        setState(() => _maritalStatus = value ?? 'unknown'),
                  ),
                  _TextOptionDropdown(
                    controller: _politicalStatusController,
                    options: PersonOptions.politicalStatuses,
                    label: '政治面貌',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _PersonFormSection(
              title: '所属与状态',
              subtitle: '记录行政村、人口状态、居住情况和就业情况',
              icon: Icons.assignment_ind_outlined,
              child: _ResponsiveFormGrid(
                fields: [
                  _ResponsiveFormField(
                    child: KeyedSubtree(
                      key: _villageFieldKey,
                      child: _BoundedDropdownField<String>(
                        label: '所属村',
                        isRequired: true,
                        errorText: _villageError,
                        value: _villageId,
                        options: [
                          for (final village in items)
                            _SelectOption(
                              value: village.id,
                              label: village.name,
                            ),
                        ],
                        onChanged: (value) => setState(() {
                          _villageId = value;
                          _villageError = null;
                        }),
                      ),
                    ),
                  ),
                  _ResponsiveFormField(
                    child: _BoundedDropdownField<String>(
                      label: '人口状态',
                      isRequired: true,
                      value: _populationStatus,
                      options: [
                        for (final option in PersonOptions.populationStatuses)
                          _SelectOption(
                            value: option.code,
                            label: option.label,
                          ),
                      ],
                      onChanged: (value) =>
                          setState(() => _populationStatus = value ?? 'normal'),
                    ),
                  ),
                  _ResponsiveFormField(
                    child: _PersonOptionDropdown(
                      label: '居住状态',
                      isRequired: true,
                      value: _residenceStatus,
                      options: PersonOptions.residenceStatuses,
                      onChanged: (value) => setState(
                        () => _residenceStatus = value ?? 'resident_village',
                      ),
                    ),
                  ),
                  _ResponsiveFormField(
                    child: _PersonOptionDropdown(
                      label: '就业状态',
                      value: _employmentStatus,
                      options: PersonOptions.employmentStatuses,
                      onChanged: (value) => setState(
                        () => _employmentStatus = value ?? 'unknown',
                      ),
                    ),
                  ),
                  _ResponsiveFormField(
                    child: KeyedSubtree(
                      key: _contactPhoneFieldKey,
                      child: TextField(
                        controller: _contactPhoneController,
                        keyboardType: TextInputType.phone,
                        style: _personFormValueStyle(context),
                        onChanged: (_) {
                          if (_contactPhoneError != null) {
                            setState(() => _contactPhoneError = null);
                          }
                        },
                        decoration: _fieldDecoration(
                          '手机号',
                          errorText: _contactPhoneError,
                        ),
                      ),
                    ),
                  ),
                  if (PersonAgeRules.isDeceased(_populationStatus) ||
                      _deathDateController.text.trim().isNotEmpty)
                    _ResponsiveFormField(
                      child: KeyedSubtree(
                        key: _deathDateFieldKey,
                        child: TextField(
                          controller: _deathDateController,
                          keyboardType: TextInputType.datetime,
                          style: _personFormValueStyle(context),
                          onChanged: (_) {
                            if (_deathDateError != null) {
                              setState(() => _deathDateError = null);
                            }
                          },
                          decoration: _fieldDecoration(
                            '死亡日期',
                            hintText: 'YYYY-MM-DD',
                            isRequired: PersonAgeRules.isDeceased(
                              _populationStatus,
                            ),
                            errorText: _deathDateError,
                            suffixIcon: IconButton(
                              tooltip: '选择死亡日期',
                              onPressed: _isSaving ? null : _pickDeathDate,
                              icon: const Icon(Icons.event_outlined),
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _PersonFormSection(
              title: '特殊群体',
              subtitle: '维护民政救助、残疾和特定身份信息',
              icon: Icons.diversity_1_outlined,
              child: _SpecialPopulationLayout(
                civilAssistance: _SpecialPopulationGroup(
                  title: '民政救助',
                  icon: Icons.volunteer_activism_outlined,
                  tone: _SpecialPopulationTone.assistance,
                  child: _CivilAssistanceSelector(
                    value: _civilAssistanceType,
                    onChanged: (value) => setState(() {
                      _civilAssistanceType = value;
                      _receivesDibao = value == 'dibao';
                      _receivesExtremePovertySupport =
                          value == 'extreme_poverty_support';
                    }),
                  ),
                ),
                disability: _SpecialPopulationGroup(
                  title: '残疾',
                  icon: Icons.accessible_forward_outlined,
                  tone: _SpecialPopulationTone.disability,
                  child: _SpecialPopulationGrid(
                    children: [
                      _PersonOptionDropdown(
                        label: '残疾类型',
                        value: _disabilityType,
                        options: PersonOptions.disabilityTypes,
                        onChanged: (value) =>
                            setState(() => _disabilityType = value ?? 'none'),
                      ),
                      _PersonOptionDropdown(
                        label: '残疾等级',
                        value: _disabilityLevel,
                        options: PersonOptions.disabilityLevels,
                        onChanged: (value) =>
                            setState(() => _disabilityLevel = value ?? 'none'),
                      ),
                    ],
                  ),
                ),
                specificIdentity: _SpecialPopulationGroup(
                  title: '特定身份',
                  icon: Icons.badge_outlined,
                  tone: _SpecialPopulationTone.identity,
                  child: _SpecificIdentitySelector(
                    value: _normalizedSpecificIdentity,
                    onChanged: (value) =>
                        setState(() => _specificIdentity = value),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 14),
            _PersonFormSection(
              title: '地址与备注',
              subtitle: '保留户籍、现居住地和走访核验补充说明',
              icon: Icons.map_outlined,
              child: _ResponsiveFormGrid(
                fields: [
                  _ResponsiveFormField(
                    span: 2,
                    child: KeyedSubtree(
                      key: _registeredAddressFieldKey,
                      child: TextField(
                        controller: _registeredAddressController,
                        style: _personFormValueStyle(context),
                        onChanged: (_) {
                          if (_registeredAddressError != null) {
                            setState(() => _registeredAddressError = null);
                          }
                        },
                        decoration: _fieldDecoration(
                          '户籍地址',
                          isRequired: true,
                          errorText: _registeredAddressError,
                        ),
                      ),
                    ),
                  ),
                  _ResponsiveFormField(
                    span: 2,
                    child: KeyedSubtree(
                      key: _currentAddressFieldKey,
                      child: TextField(
                        controller: _currentAddressController,
                        style: _personFormValueStyle(context),
                        onChanged: (_) {
                          if (_currentAddressError != null) {
                            setState(() => _currentAddressError = null);
                          }
                        },
                        decoration: _fieldDecoration(
                          '现住址',
                          isRequired: true,
                          errorText: _currentAddressError,
                        ),
                      ),
                    ),
                  ),
                  _ResponsiveFormField(
                    fullWidth: true,
                    child: _RemarkField(controller: _remarkController),
                  ),
                ],
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 12),
              _FormErrorBanner(message: _error!),
            ],
          ],
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (error, stackTrace) => ListTile(
        leading: const Icon(Icons.error_outline_rounded),
        title: const Text('村级数据加载失败'),
        subtitle: Text('$error'),
      ),
    );

    return WorkbenchPageScaffold(
      title: isCreate ? '新增人员' : '编辑个人档案',
      description: isCreate
          ? '录入身份、归属关系与业务信息，建立一份完整人员档案。'
          : '更新人员档案，保存后将记录本次变更。',
      type: WorkbenchPageType.detail,
      parentLabel: '人员管理',
      showBackButton: true,
      onBack: _isSaving ? null : () => context.go(backLocation),
      backTooltip: isCreate ? '取消新增并返回人员管理' : '取消编辑并返回个人档案',
      metadata: [
        WorkbenchPageMeta(label: '档案状态', value: status, icon: statusIcon),
      ],
      primaryAction: WorkbenchPageAction.primary(
        onPressed: formReady ? _save : null,
        icon: Icons.save_rounded,
        label: _isSaving ? '保存中' : '保存档案',
      ),
      children: [content],
    );
  }

  bool get _hasPhoto =>
      _selectedPhotoPath != null ||
      (!_removePhoto && widget.initial?.photoAttachmentId != null);

  void _applyQuickFill(String source) {
    final result = PersonQuickFillParser.parse(source);
    if (result.isEmpty) {
      AppNotifications.warning('未识别到可填入的人员信息');
      return;
    }

    setState(() {
      if (result.name case final value?) {
        _nameController.text = value;
        _nameError = null;
      }
      if (result.gender case final value?) _gender = value;
      if (result.idCardNo case final value?) {
        _idCardController.text = value;
        _idCardError = null;
      }
      if (result.birthDate case final value?) {
        _birthDateController.text = value;
        _birthDateError = null;
      }
      if (result.ethnicity case final value?) {
        _ethnicityController.text = value;
        _ethnicityError = null;
      }
      if (result.address case final value?) {
        _registeredAddressController.text = value;
        _currentAddressController.text = value;
        _registeredAddressError = null;
        _currentAddressError = null;
      }
      _error = null;
    });

    AppNotifications.success(
      '已识别并填入 ${result.populatedFields.length} 项：'
      '${result.populatedFields.join('、')}',
    );
  }

  Future<void> _pickPhoto() async {
    final result = await FilePicker.pickFiles(
      dialogTitle: '选择人员头像',
      type: FileType.custom,
      allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
      allowMultiple: false,
      withData: false,
    );
    final path = result?.files.single.path;
    if (path == null || !mounted) return;

    try {
      final bytes = await File(path).readAsBytes();
      await _editPhoto(bytes, failureMessage: '无法读取所选图片，请更换文件');
    } on Object catch (error) {
      _showPhotoError(error, fallbackMessage: '无法读取所选图片，请更换文件');
    }
  }

  Future<void> _takePhoto() async {
    if (!Platform.isMacOS && !Platform.isWindows) {
      setState(() => _photoError = '当前系统暂不支持直接拍照');
      return;
    }
    final bytes = await showDialog<Uint8List>(
      context: context,
      barrierDismissible: false,
      builder: (context) => const _PersonPhotoCameraDialog(),
    );
    if (bytes == null || !mounted) return;
    await _editPhoto(bytes, failureMessage: '无法处理拍摄照片，请重新拍摄');
  }

  Future<void> _editPhoto(
    Uint8List bytes, {
    required String failureMessage,
  }) async {
    try {
      if (bytes.length > 10 * 1024 * 1024) {
        throw const FormatException('头像文件不能超过 10MB');
      }
      final codec = await ui.instantiateImageCodec(
        bytes,
        targetWidth: 48,
        targetHeight: 64,
      );
      final frame = await codec.getNextFrame();
      frame.image.dispose();
      codec.dispose();
      if (!mounted) return;

      final croppedBytes = await showDialog<Uint8List>(
        context: context,
        barrierDismissible: false,
        builder: (context) => _PersonPhotoCropDialog(imageBytes: bytes),
      );
      if (croppedBytes == null || !mounted) return;

      final temporaryDirectory = await getTemporaryDirectory();
      final photoDraftDirectory = Directory(
        '${temporaryDirectory.path}${Platform.pathSeparator}'
        'population_workbench${Platform.pathSeparator}person_photo_drafts',
      );
      await photoDraftDirectory.create(recursive: true);
      final croppedFile = File(
        '${photoDraftDirectory.path}${Platform.pathSeparator}'
        'person_photo_${DateTime.now().microsecondsSinceEpoch}'
        '${_croppedPhotoExtension(croppedBytes)}',
      );
      await croppedFile.writeAsBytes(croppedBytes, flush: true);
      if (!mounted) {
        await _deleteTemporaryPhoto(croppedFile.path);
        return;
      }

      final previousTemporaryPath = _temporaryPhotoPath;
      setState(() {
        _selectedPhotoPath = croppedFile.path;
        _temporaryPhotoPath = croppedFile.path;
        _removePhoto = false;
        _photoError = null;
      });
      unawaited(_deleteTemporaryPhoto(previousTemporaryPath));
    } on Object catch (error) {
      _showPhotoError(error, fallbackMessage: failureMessage);
    }
  }

  void _showPhotoError(Object error, {required String fallbackMessage}) {
    if (!mounted) return;
    setState(() {
      _photoError = error is FormatException ? error.message : fallbackMessage;
    });
  }

  void _removeSelectedPhoto() {
    final temporaryPhotoPath = _temporaryPhotoPath;
    setState(() {
      _selectedPhotoPath = null;
      _temporaryPhotoPath = null;
      _removePhoto = true;
      _photoError = null;
    });
    unawaited(_deleteTemporaryPhoto(temporaryPhotoPath));
  }

  Future<void> _deleteTemporaryPhoto(String? path) async {
    if (path == null) return;
    try {
      final file = File(path);
      if (await file.exists()) await file.delete();
    } on FileSystemException {
      // Temporary drafts can also be cleaned by the operating system.
    }
  }

  Future<void> _pickBirthDate() async {
    final today = PersonAgeRules.dateOnly(DateTime.now());
    final currentValue = PersonAgeRules.parseIsoDate(_birthDateController.text);
    final firstDate = PersonAgeRules.subtractYears(today, 150);
    final selected = await showDatePicker(
      context: context,
      initialDate:
          currentValue != null &&
              !currentValue.isBefore(firstDate) &&
              !currentValue.isAfter(today)
          ? currentValue
          : DateTime(today.year - 30, today.month, today.day),
      firstDate: firstDate,
      lastDate: today,
      helpText: '选择出生日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _birthDateController.text = PersonAgeRules.isoDate(selected);
      _birthDateError = null;
    });
  }

  Future<void> _pickDeathDate() async {
    final today = PersonAgeRules.dateOnly(DateTime.now());
    final birthDate = PersonAgeRules.parseIsoDate(_birthDateController.text);
    final currentValue = PersonAgeRules.parseIsoDate(_deathDateController.text);
    final firstDate = birthDate ?? PersonAgeRules.subtractYears(today, 150);
    final selected = await showDatePicker(
      context: context,
      initialDate:
          currentValue != null &&
              !currentValue.isBefore(firstDate) &&
              !currentValue.isAfter(today)
          ? currentValue
          : today,
      firstDate: firstDate,
      lastDate: today,
      helpText: '选择死亡日期',
      cancelText: '取消',
      confirmText: '确定',
    );
    if (selected == null || !mounted) return;
    setState(() {
      _deathDateController.text = PersonAgeRules.isoDate(selected);
      _deathDateError = null;
    });
  }

  Future<void> _save() async {
    final nameError = _nameController.text.trim().isEmpty ? '请输入姓名' : null;
    final normalizedIdCard = _normalizeIdCard(_idCardController.text);
    final idCardError = normalizedIdCard.isEmpty
        ? '请输入身份证号'
        : !_isValidIdCard(normalizedIdCard)
        ? '身份证号格式不正确'
        : null;
    final birthDate = _birthDateController.text.trim();
    final deathReference = PersonAgeRules.parseIsoDate(
      _deathDateController.text,
    );
    final birthDateError = PersonAgeRules.validationError(
      birthDate,
      idCardNo: normalizedIdCard,
      referenceDate:
          PersonAgeRules.isDeceased(_populationStatus) && deathReference != null
          ? deathReference
          : null,
    );
    final deathDate = _deathDateController.text.trim();
    final parsedBirthDate = PersonAgeRules.parseIsoDate(birthDate);
    final isDeceased = PersonAgeRules.isDeceased(_populationStatus);
    final deathDateError = isDeceased && deathDate.isEmpty
        ? '死亡状态需填写死亡日期'
        : deathDate.isNotEmpty && deathReference == null
        ? '死亡日期格式应为 YYYY-MM-DD'
        : deathReference != null && deathReference.isAfter(DateTime.now())
        ? '死亡日期不能晚于今天'
        : deathReference != null &&
              parsedBirthDate != null &&
              deathReference.isBefore(parsedBirthDate)
        ? '死亡日期不能早于出生日期'
        : null;
    final normalizedPhone = _normalizeMobilePhone(_contactPhoneController.text);
    final contactPhoneError =
        normalizedPhone.isNotEmpty &&
            !RegExp(r'^1[3-9]\d{9}$').hasMatch(normalizedPhone)
        ? '请输入有效的 11 位手机号'
        : null;
    final ethnicityError = _ethnicityController.text.trim().isEmpty
        ? '请选择民族'
        : null;
    final villageError = _villageId == null ? '请选择所属村' : null;
    final registeredAddressError =
        _registeredAddressController.text.trim().isEmpty ? '请输入户籍地址' : null;
    final currentAddressError = _currentAddressController.text.trim().isEmpty
        ? '请输入现住址'
        : null;
    final missingRequiredFields = [
      if (nameError != null) '姓名',
      if (normalizedIdCard.isEmpty) '身份证号',
      if (ethnicityError != null) '民族',
      if (villageError != null) '所属村',
      if (registeredAddressError != null) '户籍地址',
      if (currentAddressError != null) '现住址',
      if (isDeceased && deathDateError != null) '死亡日期',
    ];
    final invalidFormatFields = [
      if (idCardError != null && normalizedIdCard.isNotEmpty) '身份证号',
      if (birthDateError != null) '出生日期',
      if (!isDeceased && deathDateError != null) '死亡日期',
      if (contactPhoneError != null) '手机号',
    ];
    if (nameError != null ||
        idCardError != null ||
        birthDateError != null ||
        deathDateError != null ||
        contactPhoneError != null ||
        ethnicityError != null ||
        villageError != null ||
        registeredAddressError != null ||
        currentAddressError != null) {
      setState(() {
        _nameError = nameError;
        _idCardError = idCardError;
        _birthDateError = birthDateError;
        _deathDateError = deathDateError;
        _ethnicityError = ethnicityError;
        _villageError = villageError;
        _registeredAddressError = registeredAddressError;
        _currentAddressError = currentAddressError;
        _contactPhoneError = contactPhoneError;
        _error = null;
      });
      _showFormValidationToast(
        missingFields: missingRequiredFields,
        invalidFields: invalidFormatFields,
      );
      _revealRequiredField(
        nameError != null
            ? _nameFieldKey
            : idCardError != null
            ? _idCardFieldKey
            : birthDateError != null
            ? _birthDateFieldKey
            : deathDateError != null
            ? _deathDateFieldKey
            : ethnicityError != null
            ? _ethnicityFieldKey
            : villageError != null
            ? _villageFieldKey
            : contactPhoneError != null
            ? _contactPhoneFieldKey
            : registeredAddressError != null
            ? _registeredAddressFieldKey
            : _currentAddressFieldKey,
      );
      return;
    }

    final writeContext = ref.read(currentWriteContextProvider);
    final villageId = _villageId!;
    if (writeContext == null) return;

    setState(() {
      _isSaving = true;
      _nameError = null;
      _idCardError = null;
      _birthDateError = null;
      _deathDateError = null;
      _ethnicityError = null;
      _villageError = null;
      _registeredAddressError = null;
      _currentAddressError = null;
      _contactPhoneError = null;
      _error = null;
    });
    try {
      final service = ref.read(peopleServiceProvider);
      final initial = widget.initial;
      var photoAttachmentId = _removePhoto ? null : initial?.photoAttachmentId;
      final selectedPhotoPath = _selectedPhotoPath;
      if (selectedPhotoPath != null) {
        final packagePath = ref
            .read(packageSessionControllerProvider)
            .packagePath;
        if (packagePath == null) {
          throw const AttachmentException('数据包路径不可用，无法保存头像');
        }
        photoAttachmentId = await ref
            .read(attachmentServiceProvider)
            .uploadAttachment(
              writeContext,
              packageDirectory: Directory(packagePath),
              input: UploadAttachmentInput(
                sourcePath: selectedPhotoPath,
                attachmentType: AttachmentTypeCatalog.personPhoto,
              ),
            );
      }
      final personId = initial == null
          ? await service.createPerson(
              writeContext,
              CreatePersonInput(
                name: _nameController.text,
                gender: _gender,
                villageId: villageId,
                populationStatus: _populationStatus,
                residenceStatus: _residenceStatus,
                formerName: _formerNameController.text,
                idCardNo: normalizedIdCard,
                birthDate: birthDate,
                ethnicity: _ethnicityController.text,
                politicalStatus: _politicalStatusController.text,
                photoAttachmentId: photoAttachmentId,
                registeredAddress: _registeredAddressController.text,
                currentAddress: _currentAddressController.text,
                contactPhone: normalizedPhone,
                employmentStatus: _employmentStatus,
                educationLevel: _educationLevel,
                schoolStatus: _schoolStatus,
                schoolStage: _schoolStage,
                schoolName: _schoolNameController.text,
                schoolGrade: _schoolGradeController.text,
                maritalStatus: _maritalStatus,
                deathDate: _deathDateController.text,
                workAbilityStatus: _workAbilityStatus,
                laborSkillType: _laborSkillType,
                isReturnEntrepreneur: _isReturnEntrepreneur,
                isNewProfessionalFarmer: _isNewProfessionalFarmer,
                receivesDibao: _receivesDibao,
                receivesExtremePovertySupport: _receivesExtremePovertySupport,
                civilAssistanceType: _civilAssistanceType,
                disabilityLevel: _disabilityLevel,
                disabilityType: _disabilityType,
                isLeftBehindChild:
                    _normalizedSpecificIdentity == 'left_behind_child',
                isVeteran: _normalizedSpecificIdentity == 'veteran',
                specificIdentity: _normalizedSpecificIdentity,
                remark: _remarkController.text,
              ),
            )
          : initial.id;
      if (initial != null) {
        await service.updatePerson(
          writeContext,
          UpdatePersonInput(
            personId: initial.id,
            name: _nameController.text,
            gender: _gender,
            villageId: villageId,
            populationStatus: _populationStatus,
            residenceStatus: _residenceStatus,
            formerName: _formerNameController.text,
            idCardNo: normalizedIdCard,
            birthDate: birthDate,
            ethnicity: _ethnicityController.text,
            politicalStatus: _politicalStatusController.text,
            photoAttachmentId: photoAttachmentId,
            registeredAddress: _registeredAddressController.text,
            currentAddress: _currentAddressController.text,
            contactPhone: normalizedPhone,
            employmentStatus: _employmentStatus,
            educationLevel: _educationLevel,
            schoolStatus: _schoolStatus,
            schoolStage: _schoolStage,
            schoolName: _schoolNameController.text,
            schoolGrade: _schoolGradeController.text,
            maritalStatus: _maritalStatus,
            deathDate: _deathDateController.text,
            workAbilityStatus: _workAbilityStatus,
            laborSkillType: _laborSkillType,
            isReturnEntrepreneur: _isReturnEntrepreneur,
            isNewProfessionalFarmer: _isNewProfessionalFarmer,
            receivesDibao: _receivesDibao,
            receivesExtremePovertySupport: _receivesExtremePovertySupport,
            civilAssistanceType: _civilAssistanceType,
            disabilityLevel: _disabilityLevel,
            disabilityType: _disabilityType,
            isLeftBehindChild:
                _normalizedSpecificIdentity == 'left_behind_child',
            isVeteran: _normalizedSpecificIdentity == 'veteran',
            specificIdentity: _normalizedSpecificIdentity,
            remark: _remarkController.text,
          ),
        );
      }
      ref.invalidate(peopleListProvider);
      ref.invalidate(personDetailProvider(personId));
      if (!mounted) return;
      if (mounted) context.go('/app/people/$personId');
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }

  void _showFormValidationToast({
    required List<String> missingFields,
    required List<String> invalidFields,
  }) {
    final messages = <String>[
      if (missingFields.isNotEmpty) '请填写必填项：${missingFields.join('、')}',
      if (invalidFields.isNotEmpty) '请检查格式：${invalidFields.join('、')}',
    ];
    AppNotifications.warning(messages.join('；'));
  }

  void _revealRequiredField(GlobalKey fieldKey) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final fieldContext = fieldKey.currentContext;
      if (fieldContext == null) return;
      Scrollable.ensureVisible(
        fieldContext,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
        alignment: 0.15,
      );
    });
  }

  String _formPopulationStatus(String? value) {
    return PersonOptions.normalizePopulationStatus(value ?? 'normal');
  }

  String _formResidenceStatus(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'resident_village';
    return PersonOptions.isResidenceStatus(cleaned)
        ? cleaned
        : 'resident_village';
  }

  String _formEmploymentStatus(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'unknown';
    return PersonOptions.isEmploymentStatus(cleaned) ? cleaned : 'unknown';
  }

  String _formEducationLevel(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'unknown';
    return PersonOptions.isEducationLevel(cleaned) ? cleaned : 'unknown';
  }

  String _formSchoolStatus(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'unknown';
    return PersonOptions.isSchoolStatus(cleaned) ? cleaned : 'unknown';
  }

  String _formSchoolStage(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'unknown';
    return PersonOptions.isSchoolStage(cleaned) ? cleaned : 'unknown';
  }

  String _formMaritalStatus(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'unknown';
    return PersonOptions.isMaritalStatus(cleaned) ? cleaned : 'unknown';
  }

  String _formWorkAbilityStatus(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'able';
    return PersonOptions.isWorkAbilityStatus(cleaned) ? cleaned : 'able';
  }

  String _formLaborSkillType(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'none';
    return PersonOptions.isLaborSkillType(cleaned) ? cleaned : 'none';
  }

  String _formDisabilityLevel(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'none';
    return PersonOptions.isDisabilityLevel(cleaned) ? cleaned : 'none';
  }

  String _formDisabilityType(String? value) {
    final cleaned = value?.trim();
    if (cleaned == null || cleaned.isEmpty) return 'none';
    return PersonOptions.isDisabilityType(cleaned) ? cleaned : 'none';
  }

  String _normalizeIdCard(String value) {
    return value.replaceAll(RegExp(r'\s+'), '').toUpperCase();
  }

  String _normalizeMobilePhone(String value) {
    return value.replaceAll(RegExp(r'\s+'), '');
  }

  bool _isValidIdCard(String value) {
    final normalized = _normalizeIdCard(value);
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
        _birthDateFromIdCard(normalized) == null) {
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

  String? _birthDateFromIdCard(String value) {
    return PersonAgeRules.birthDateFromIdCard(value);
  }
}

InputDecoration _fieldDecoration(
  String label, {
  String? hintText,
  String? errorText,
  bool isRequired = false,
  Widget? suffixIcon,
}) {
  return InputDecoration(
    label: _FormFieldLabel(text: label, isRequired: isRequired),
    labelStyle: _personFormHintTextStyle,
    floatingLabelStyle: _personFormFloatingLabelTextStyle,
    hintText: hintText,
    hintStyle: _personFormHintTextStyle,
    errorText: errorText,
    suffixIcon: suffixIcon,
    border: const OutlineInputBorder(
      borderRadius: BorderRadius.all(Radius.circular(8)),
    ),
  );
}

const _personFormHintTextStyle = TextStyle(
  color: Color(0xFF8A9299),
  fontWeight: FontWeight.w400,
  letterSpacing: 0,
);

const _personFormFloatingLabelTextStyle = TextStyle(
  color: Color(0xFF58665C),
  fontWeight: FontWeight.w600,
  letterSpacing: 0,
);

TextStyle _personFormValueStyle(BuildContext context) {
  return Theme.of(context).textTheme.bodyLarge?.copyWith(
        color: Colors.black,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
      ) ??
      const TextStyle(color: Colors.black, fontWeight: FontWeight.w700);
}

class _FormFieldLabel extends StatelessWidget {
  const _FormFieldLabel({required this.text, required this.isRequired});

  final String text;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text),
          if (isRequired)
            TextSpan(
              text: ' *',
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontWeight: FontWeight.w800,
              ),
            ),
        ],
      ),
    );
  }
}

class _PersonQuickFillPanel extends StatefulWidget {
  const _PersonQuickFillPanel({required this.enabled, required this.onApply});

  final bool enabled;
  final ValueChanged<String> onApply;

  @override
  State<_PersonQuickFillPanel> createState() => _PersonQuickFillPanelState();
}

class _PersonQuickFillPanelState extends State<_PersonQuickFillPanel> {
  final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final canApply = widget.enabled && _controller.text.trim().isNotEmpty;

    return Material(
      color: colorScheme.secondaryContainer.withValues(alpha: 0.28),
      shape: RoundedRectangleBorder(
        side: BorderSide(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          leading: Icon(
            Icons.document_scanner_outlined,
            color: colorScheme.secondary,
          ),
          title: Text(
            '快速识别填充',
            style: textTheme.titleSmall?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
          tilePadding: const EdgeInsets.symmetric(horizontal: 14),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          children: [
            TextField(
              controller: _controller,
              enabled: widget.enabled,
              minLines: 5,
              maxLines: 10,
              keyboardType: TextInputType.multiline,
              style: _personFormValueStyle(
                context,
              ).copyWith(fontWeight: FontWeight.w500),
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: '证件识别文本',
                alignLabelWithHint: true,
                filled: true,
                fillColor: colorScheme.surfaceContainerLowest,
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
                suffixIcon: _controller.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: '清空文本',
                        onPressed: widget.enabled
                            ? () {
                                _controller.clear();
                                setState(() {});
                              }
                            : null,
                        icon: const Icon(Icons.clear_rounded),
                      ),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                IconButton.outlined(
                  tooltip: '粘贴剪贴板',
                  onPressed: widget.enabled ? _pasteFromClipboard : null,
                  icon: const Icon(Icons.content_paste_rounded),
                ),
                const SizedBox(width: 8),
                FilledButton.icon(
                  onPressed: canApply
                      ? () => widget.onApply(_controller.text)
                      : null,
                  icon: const Icon(Icons.auto_fix_high_rounded),
                  label: const Text('识别填入'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pasteFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    if (!mounted) return;
    final text = data?.text?.trim();
    if (text == null || text.isEmpty) {
      AppNotifications.warning('剪贴板中没有可粘贴的文本');
      return;
    }
    _controller.text = text;
    _controller.selection = TextSelection.collapsed(offset: text.length);
    setState(() {});
  }
}

class _FormRequirementLegend extends StatelessWidget {
  const _FormRequirementLegend();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Align(
      alignment: Alignment.centerRight,
      child: Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '* ',
              style: TextStyle(
                color: theme.colorScheme.error,
                fontWeight: FontWeight.w800,
              ),
            ),
            const TextSpan(text: '为必填，其余为选填'),
          ],
        ),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
          letterSpacing: 0,
        ),
      ),
    );
  }
}

class _PersonFormSection extends StatelessWidget {
  const _PersonFormSection({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLowest,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colorScheme.primary.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(7),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(7),
                    child: Icon(icon, size: 18, color: colorScheme.primary),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: textTheme.titleMedium?.copyWith(
                          color: colorScheme.onSurface,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            Divider(height: 18, color: colorScheme.outlineVariant),
            child,
          ],
        ),
      ),
    );
  }
}

class _IdentityPhotoLayout extends StatelessWidget {
  const _IdentityPhotoLayout({required this.photo, required this.fields});

  final Widget photo;
  final List<Widget> fields;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final form = _IdentityFormGrid(fields: fields);
        if (constraints.maxWidth < 760) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [photo, const SizedBox(height: 18), form],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 150, child: photo),
            const SizedBox(width: 20),
            Expanded(child: form),
          ],
        );
      },
    );
  }
}

class _PersonPhotoPicker extends StatelessWidget {
  const _PersonPhotoPicker({
    required this.selectedPhotoPath,
    required this.existingPhotoBytes,
    required this.errorMessage,
    required this.enabled,
    required this.onPick,
    required this.onTakePhoto,
    required this.onRemove,
  });

  final String? selectedPhotoPath;
  final Future<Uint8List>? existingPhotoBytes;
  final String? errorMessage;
  final bool enabled;
  final VoidCallback onPick;
  final VoidCallback onTakePhoto;
  final VoidCallback? onRemove;

  bool get _hasPhoto => selectedPhotoPath != null || existingPhotoBytes != null;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: '人员头像',
          image: true,
          child: SizedBox(
            width: 138,
            height: 174,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                border: Border.all(color: colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(8),
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(7),
                child: _buildPreview(context),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        SizedBox(
          width: 138,
          height: 42,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _photoActionButton(
                context: context,
                label: _hasPhoto ? '更换人员头像' : '选择人员头像',
                icon: _hasPhoto
                    ? Icons.find_replace_rounded
                    : Icons.photo_library_outlined,
                onPressed: enabled ? onPick : null,
              ),
              const SizedBox(width: 6),
              _photoActionButton(
                context: context,
                label: '拍照上传人员头像',
                icon: Icons.photo_camera_outlined,
                onPressed: enabled ? onTakePhoto : null,
              ),
              if (onRemove != null) ...[
                const SizedBox(width: 6),
                _photoActionButton(
                  context: context,
                  label: '移除人员头像',
                  icon: Icons.delete_outline_rounded,
                  onPressed: enabled ? onRemove : null,
                  foregroundColor: colorScheme.error,
                ),
              ],
            ],
          ),
        ),
        if (errorMessage != null) ...[
          const SizedBox(height: 7),
          SizedBox(
            width: 150,
            child: Text(
              errorMessage!,
              style: textTheme.bodySmall?.copyWith(
                color: colorScheme.error,
                height: 1.35,
                letterSpacing: 0,
              ),
            ),
          ),
        ],
      ],
    );
  }

  Widget _photoActionButton({
    required BuildContext context,
    required String label,
    required IconData icon,
    required VoidCallback? onPressed,
    Color? foregroundColor,
  }) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: label,
      child: SizedBox.square(
        dimension: 42,
        child: IconButton.outlined(
          tooltip: label,
          onPressed: onPressed,
          icon: Icon(icon, size: 18),
          style: IconButton.styleFrom(
            foregroundColor: foregroundColor,
            minimumSize: const Size.square(42),
            maximumSize: const Size.square(42),
            padding: EdgeInsets.zero,
            visualDensity: VisualDensity.standard,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            side: BorderSide(color: colorScheme.outlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(8),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPreview(BuildContext context) {
    final selectedPath = selectedPhotoPath;
    if (selectedPath != null) {
      return Image.file(
        File(selectedPath),
        key: ValueKey(selectedPath),
        fit: BoxFit.cover,
        errorBuilder: (context, error, stackTrace) => const _PhotoUnavailable(),
      );
    }
    final existing = existingPhotoBytes;
    if (existing != null) {
      return FutureBuilder<Uint8List>(
        future: existing,
        builder: (context, snapshot) {
          if (snapshot.hasData) {
            return Image.memory(
              snapshot.data!,
              fit: BoxFit.cover,
              gaplessPlayback: true,
              errorBuilder: (context, error, stackTrace) =>
                  const _PhotoUnavailable(),
            );
          }
          if (snapshot.hasError) return const _PhotoUnavailable();
          return const Center(
            child: SizedBox.square(
              dimension: 22,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        },
      );
    }
    final colorScheme = Theme.of(context).colorScheme;
    final placeholderColor = colorScheme.onSurfaceVariant.withValues(
      alpha: 0.6,
    );
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.person_outline_rounded, size: 42, color: placeholderColor),
          const SizedBox(height: 6),
          Text(
            '人员头像',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: placeholderColor,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _PersonPhotoCameraDialog extends StatefulWidget {
  const _PersonPhotoCameraDialog();

  @override
  State<_PersonPhotoCameraDialog> createState() =>
      _PersonPhotoCameraDialogState();
}

class _PersonPhotoCameraDialogState extends State<_PersonPhotoCameraDialog> {
  desktop_camera.CameraController? _windowsController;
  macos_camera.CameraMacOSController? _macOSController;
  String? _windowsError;
  String? _captureError;
  var _macOSCameraRevision = 0;
  var _isCapturing = false;

  bool get _cameraReady {
    if (Platform.isMacOS) return _macOSController != null;
    final controller = _windowsController;
    return controller != null && controller.value.isInitialized;
  }

  @override
  void initState() {
    super.initState();
    if (Platform.isWindows) unawaited(_initializeWindowsCamera());
  }

  @override
  void dispose() {
    final windowsController = _windowsController;
    if (windowsController != null) unawaited(windowsController.dispose());
    final macOSController = _macOSController;
    if (macOSController != null) unawaited(macOSController.destroy());
    super.dispose();
  }

  Future<void> _initializeWindowsCamera() async {
    final previousController = _windowsController;
    if (previousController != null) await previousController.dispose();
    if (mounted) {
      setState(() {
        _windowsController = null;
        _windowsError = null;
        _captureError = null;
      });
    }

    desktop_camera.CameraController? controller;
    try {
      final cameras = await desktop_camera.availableCameras();
      if (cameras.isEmpty) {
        if (mounted) setState(() => _windowsError = '未检测到可用摄像头');
        return;
      }
      controller = desktop_camera.CameraController(
        cameras.first,
        desktop_camera.ResolutionPreset.high,
        enableAudio: false,
      );
      await controller.initialize();
      if (!mounted) {
        await controller.dispose();
        return;
      }
      setState(() => _windowsController = controller);
    } on Object catch (error) {
      if (controller != null) await controller.dispose();
      if (mounted) {
        setState(() => _windowsError = _cameraErrorMessage(error));
      }
    }
  }

  Future<void> _retryMacOSCamera() async {
    final controller = _macOSController;
    if (controller != null) await controller.destroy();
    if (!mounted) return;
    setState(() {
      _macOSController = null;
      _captureError = null;
      _macOSCameraRevision += 1;
    });
  }

  Future<void> _capture() async {
    if (!_cameraReady || _isCapturing) return;
    setState(() {
      _isCapturing = true;
      _captureError = null;
    });
    try {
      Uint8List? bytes;
      if (Platform.isMacOS) {
        bytes = (await _macOSController!.takePicture())?.bytes;
      } else if (Platform.isWindows) {
        final file = await _windowsController!.takePicture();
        bytes = await file.readAsBytes();
      }
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('摄像头未返回有效照片');
      }
      if (!mounted) return;
      Navigator.of(context).pop(bytes);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _isCapturing = false;
        _captureError = _cameraErrorMessage(error);
      });
    }
  }

  void _close() {
    if (!_isCapturing) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth = screenSize.width > 824 ? 760.0 : screenSize.width - 64;
    final dialogHeight = screenSize.height > 704
        ? 640.0
        : screenSize.height - 64;
    return PopScope(
      canPop: !_isCapturing,
      child: Dialog(
        key: const ValueKey('person-photo-camera-dialog'),
        insetPadding: const EdgeInsets.all(32),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        child: SizedBox(
          width: dialogWidth,
          height: dialogHeight,
          child: Material(
            color: colorScheme.surface,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 12, 14),
                  child: Row(
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: SizedBox.square(
                          dimension: 38,
                          child: Icon(
                            Icons.photo_camera_outlined,
                            size: 20,
                            color: colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          '拍摄人员头像',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0,
                              ),
                        ),
                      ),
                      Semantics(
                        button: true,
                        label: '关闭拍照窗口',
                        child: IconButton(
                          onPressed: _isCapturing ? null : _close,
                          icon: const Icon(Icons.close_rounded),
                        ),
                      ),
                    ],
                  ),
                ),
                Divider(height: 1, color: colorScheme.outlineVariant),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(8),
                      child: ColoredBox(
                        color: Colors.black,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            _buildCameraPreview(),
                            if (_cameraReady)
                              const IgnorePointer(child: _PhotoCaptureGuide()),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
                Divider(height: 1, color: colorScheme.outlineVariant),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          _captureError ?? '',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: colorScheme.error,
                                letterSpacing: 0,
                              ),
                        ),
                      ),
                      TextButton(
                        onPressed: _isCapturing ? null : _close,
                        child: const Text('取消'),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: _cameraReady && !_isCapturing
                            ? _capture
                            : null,
                        icon: _isCapturing
                            ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.camera_rounded, size: 18),
                        label: Text(_isCapturing ? '正在拍摄' : '拍摄照片'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildCameraPreview() {
    if (Platform.isMacOS) {
      return macos_camera.CameraMacOSView(
        key: ValueKey('macos-camera-$_macOSCameraRevision'),
        fit: BoxFit.cover,
        enableAudio: false,
        cameraMode: macos_camera.CameraMacOSMode.photo,
        pictureFormat: macos_camera.PictureFormat.jpg,
        resolution: macos_camera.PictureResolution.veryHigh,
        isVideoMirrored: true,
        onCameraInizialized: (controller) {
          if (!mounted) {
            unawaited(controller.destroy());
            return;
          }
          setState(() => _macOSController = controller);
        },
        onCameraLoading: (error) => _CameraPreviewStatus(
          isLoading: error == null,
          message: error == null ? '正在连接摄像头' : _cameraErrorMessage(error),
          onRetry: error == null ? null : () => unawaited(_retryMacOSCamera()),
        ),
      );
    }
    if (Platform.isWindows) {
      final error = _windowsError;
      if (error != null) {
        return _CameraPreviewStatus(
          message: error,
          onRetry: () => unawaited(_initializeWindowsCamera()),
        );
      }
      final controller = _windowsController;
      if (controller == null || !controller.value.isInitialized) {
        return const _CameraPreviewStatus(isLoading: true, message: '正在连接摄像头');
      }
      final previewSize = controller.value.previewSize;
      if (previewSize == null) return desktop_camera.CameraPreview(controller);
      return FittedBox(
        fit: BoxFit.cover,
        clipBehavior: Clip.hardEdge,
        child: SizedBox(
          width: previewSize.width,
          height: previewSize.height,
          child: desktop_camera.CameraPreview(controller),
        ),
      );
    }
    return const _CameraPreviewStatus(message: '当前系统暂不支持直接拍照');
  }
}

class _CameraPreviewStatus extends StatelessWidget {
  const _CameraPreviewStatus({
    required this.message,
    this.isLoading = false,
    this.onRetry,
  });

  final String message;
  final bool isLoading;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (isLoading)
              const SizedBox.square(
                dimension: 26,
                child: CircularProgressIndicator(strokeWidth: 2.4),
              )
            else
              Icon(
                Icons.videocam_off_outlined,
                size: 36,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            const SizedBox(height: 14),
            Text(
              message,
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: Colors.white,
                letterSpacing: 0,
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('重新连接'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: Colors.white,
                  side: BorderSide(color: Colors.white.withValues(alpha: 0.55)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PhotoCaptureGuide extends StatelessWidget {
  const _PhotoCaptureGuide();

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _PhotoCaptureGuidePainter());
  }
}

class _PhotoCaptureGuidePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    var guideHeight = size.height * 0.78;
    var guideWidth = guideHeight * 0.75;
    final maximumWidth = size.width * 0.72;
    if (guideWidth > maximumWidth) {
      guideWidth = maximumWidth;
      guideHeight = guideWidth / 0.75;
    }
    final guideRect = Rect.fromCenter(
      center: size.center(Offset.zero),
      width: guideWidth,
      height: guideHeight,
    );
    final outsidePath = Path.combine(
      PathOperation.difference,
      Path()..addRect(Offset.zero & size),
      Path()..addRRect(
        RRect.fromRectAndRadius(guideRect, const Radius.circular(6)),
      ),
    );
    canvas.drawPath(
      outsidePath,
      Paint()..color = Colors.black.withValues(alpha: 0.3),
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(guideRect, const Radius.circular(6)),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = Colors.white.withValues(alpha: 0.9),
    );
  }

  @override
  bool shouldRepaint(covariant _PhotoCaptureGuidePainter oldDelegate) => false;
}

String _cameraErrorMessage(Object error) {
  final message = error.toString().toLowerCase();
  if (message.contains('denied') ||
      message.contains('permission') ||
      message.contains('notauthorized') ||
      message.contains('not authorized')) {
    return '无法使用摄像头，请在系统设置中允许摄像头访问';
  }
  if (message.contains('no camera') || message.contains('not found')) {
    return '未检测到可用摄像头';
  }
  return '摄像头连接失败，请检查设备后重试';
}

String _croppedPhotoExtension(Uint8List bytes) {
  final isJpeg = bytes.length >= 2 && bytes[0] == 0xff && bytes[1] == 0xd8;
  return isJpeg ? '.jpg' : '.png';
}

class _PersonPhotoCropDialog extends StatefulWidget {
  const _PersonPhotoCropDialog({required this.imageBytes});

  final Uint8List imageBytes;

  @override
  State<_PersonPhotoCropDialog> createState() => _PersonPhotoCropDialogState();
}

class _PersonPhotoCropDialogState extends State<_PersonPhotoCropDialog> {
  CropController _cropController = CropController();
  CropStatus _cropStatus = CropStatus.nothing;
  int _editorRevision = 0;
  int _undoCount = 0;
  int _redoCount = 0;
  bool _isCropping = false;
  String? _errorMessage;

  bool get _editorReady => _cropStatus == CropStatus.ready && !_isCropping;

  void _resetEditor() {
    if (!_editorReady) return;
    setState(() {
      _cropController = CropController();
      _editorRevision += 1;
      _cropStatus = CropStatus.loading;
      _undoCount = 0;
      _redoCount = 0;
      _errorMessage = null;
    });
  }

  void _confirmCrop() {
    if (!_editorReady) return;
    setState(() {
      _isCropping = true;
      _errorMessage = null;
    });
    _cropController.crop();
  }

  void _handleCropResult(CropResult result) {
    if (!mounted) return;
    switch (result) {
      case CropSuccess(:final croppedImage):
        Navigator.of(context).pop(croppedImage);
      case CropFailure():
        setState(() {
          _isCropping = false;
          _errorMessage = '图像处理失败，请调整后重试';
        });
    }
  }

  void _close() {
    if (!_isCropping) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final viewport = MediaQuery.sizeOf(context);
    final dialogHeight = (viewport.height - 48).clamp(400.0, 680.0);

    return PopScope(
      canPop: !_isCropping,
      child: Dialog(
        key: const ValueKey('person-photo-crop-dialog'),
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        backgroundColor: colorScheme.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: 12,
        shadowColor: Colors.black.withValues(alpha: 0.2),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          side: BorderSide(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: SizedBox(
          width: 840,
          height: dialogHeight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 64,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 10, 0),
                  child: Row(
                    children: [
                      Container(
                        width: 34,
                        height: 34,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Icon(
                          Icons.crop_rounded,
                          size: 19,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '编辑人员头像',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '固定人像比例 3:4',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                                letterSpacing: 0,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        onPressed: _isCropping ? null : _close,
                        tooltip: '关闭',
                        icon: const Icon(Icons.close_rounded),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(height: 1, color: colorScheme.outlineVariant),
              Expanded(
                child: ColoredBox(
                  color: const Color(0xff111416),
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Crop(
                              key: ValueKey(_editorRevision),
                              image: widget.imageBytes,
                              controller: _cropController,
                              onCropped: _handleCropResult,
                              aspectRatio: 3 / 4,
                              initialRectBuilder:
                                  InitialRectBuilder.withSizeAndRatio(
                                    size: 0.84,
                                    aspectRatio: 3 / 4,
                                  ),
                              interactive: true,
                              fixCropRect: true,
                              baseColor: const Color(0xff171b1e),
                              maskColor: Colors.black.withValues(alpha: 0.64),
                              radius: 2,
                              filterQuality: FilterQuality.high,
                              scrollZoomSensitivity: 0.06,
                              willUpdateScale: (scale) => scale <= 8,
                              cornerDotBuilder: (size, alignment) =>
                                  SizedBox.square(dimension: size),
                              overlayBuilder: (context, rect) =>
                                  const _PhotoCropOverlay(),
                              progressIndicator: const SizedBox.square(
                                dimension: 26,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              ),
                              onStatusChanged: (status) {
                                if (!mounted) return;
                                setState(() => _cropStatus = status);
                              },
                              onHistoryChanged: (history) {
                                if (!mounted) return;
                                setState(() {
                                  _undoCount = history.undoCount;
                                  _redoCount = history.redoCount;
                                });
                              },
                            ),
                          ),
                          Positioned(
                            top: 10,
                            right: 10,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.68),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.16),
                                ),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Padding(
                                padding: EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                child: Text(
                                  '3 : 4',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (_errorMessage != null)
                Container(
                  color: colorScheme.errorContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 18,
                    vertical: 8,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 17,
                        color: colorScheme.onErrorContainer,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: textTheme.bodySmall?.copyWith(
                            color: colorScheme.onErrorContainer,
                            letterSpacing: 0,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              Divider(height: 1, color: colorScheme.outlineVariant),
              _buildToolbar(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildToolbar(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final tools = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _cropToolButton(
          tooltip: '撤销',
          icon: Icons.undo_rounded,
          onPressed: _editorReady && _undoCount > 0
              ? _cropController.undo
              : null,
        ),
        const SizedBox(width: 4),
        _cropToolButton(
          tooltip: '重做',
          icon: Icons.redo_rounded,
          onPressed: _editorReady && _redoCount > 0
              ? _cropController.redo
              : null,
        ),
        const SizedBox(width: 8),
        SizedBox(
          height: 24,
          child: VerticalDivider(width: 1, color: colorScheme.outlineVariant),
        ),
        const SizedBox(width: 8),
        _cropToolButton(
          tooltip: '重置图像',
          icon: Icons.restart_alt_rounded,
          onPressed: _editorReady ? _resetEditor : null,
        ),
      ],
    );
    final actions = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        OutlinedButton(
          onPressed: _isCropping ? null : _close,
          child: const Text('取消'),
        ),
        const SizedBox(width: 10),
        FilledButton.icon(
          onPressed: _editorReady ? _confirmCrop : null,
          icon: _isCropping
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Colors.white,
                  ),
                )
              : const Icon(Icons.check_rounded, size: 18),
          label: Text(_isCropping ? '处理中' : '确认裁剪'),
        ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 520;
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: compact
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Align(alignment: Alignment.centerLeft, child: tools),
                    const SizedBox(height: 10),
                    Align(alignment: Alignment.centerRight, child: actions),
                  ],
                )
              : Row(children: [tools, const Spacer(), actions]),
        );
      },
    );
  }

  Widget _cropToolButton({
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return SizedBox.square(
      dimension: 36,
      child: IconButton.outlined(
        onPressed: onPressed,
        tooltip: tooltip,
        icon: Icon(icon, size: 18),
        style: IconButton.styleFrom(
          minimumSize: const Size.square(36),
          maximumSize: const Size.square(36),
          padding: EdgeInsets.zero,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
        ),
      ),
    );
  }
}

class _PhotoCropOverlay extends StatelessWidget {
  const _PhotoCropOverlay();

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border.all(color: Colors.white, width: 2),
        borderRadius: BorderRadius.circular(2),
      ),
      child: const CustomPaint(painter: _PhotoCropGridPainter()),
    );
  }
}

class _PhotoCropGridPainter extends CustomPainter {
  const _PhotoCropGridPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1;
    final thirdWidth = size.width / 3;
    final thirdHeight = size.height / 3;
    canvas.drawLine(
      Offset(thirdWidth, 0),
      Offset(thirdWidth, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(thirdWidth * 2, 0),
      Offset(thirdWidth * 2, size.height),
      paint,
    );
    canvas.drawLine(
      Offset(0, thirdHeight),
      Offset(size.width, thirdHeight),
      paint,
    );
    canvas.drawLine(
      Offset(0, thirdHeight * 2),
      Offset(size.width, thirdHeight * 2),
      paint,
    );
  }

  @override
  bool shouldRepaint(covariant _PhotoCropGridPainter oldDelegate) => false;
}

class _PhotoUnavailable extends StatelessWidget {
  const _PhotoUnavailable();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Icon(
        Icons.broken_image_outlined,
        size: 30,
        color: Theme.of(context).colorScheme.error,
      ),
    );
  }
}

class _ResponsiveFormField {
  const _ResponsiveFormField({
    required this.child,
    this.span = 1,
    this.fullWidth = false,
  });

  final Widget child;
  final int span;
  final bool fullWidth;
}

class _IdentityFormGrid extends StatelessWidget {
  const _IdentityFormGrid({required this.fields});

  final List<Widget> fields;
  static const _spacing = 12.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 1120
            ? 4
            : constraints.maxWidth >= 560
            ? 2
            : 1;
        final fieldWidth =
            (constraints.maxWidth - _spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: _spacing,
          runSpacing: _spacing,
          children: [
            for (final field in fields)
              SizedBox(width: fieldWidth, child: field),
          ],
        );
      },
    );
  }
}

class _ResponsiveFormGrid extends StatelessWidget {
  const _ResponsiveFormGrid({required this.fields});

  final List<_ResponsiveFormField> fields;
  static const _spacing = 12.0;
  static const _runSpacing = 12.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 1020
            ? 3
            : width >= 680
            ? 2
            : 1;
        final fieldWidth = (width - _spacing * (columns - 1)) / columns;

        return Wrap(
          spacing: _spacing,
          runSpacing: _runSpacing,
          children: [
            for (final field in fields)
              SizedBox(
                width: _fieldItemWidth(
                  field: field,
                  columns: columns,
                  fieldWidth: fieldWidth,
                  spacing: _spacing,
                ),
                child: field.child,
              ),
          ],
        );
      },
    );
  }

  double _fieldItemWidth({
    required _ResponsiveFormField field,
    required int columns,
    required double fieldWidth,
    required double spacing,
  }) {
    final span = field.fullWidth
        ? columns
        : field.span > columns
        ? columns
        : field.span;
    return fieldWidth * span + spacing * (span - 1);
  }
}

class _SelectOption<T> {
  const _SelectOption({required this.value, required this.label});

  final T value;
  final String label;
}

class _BoundedDropdownField<T> extends StatelessWidget {
  const _BoundedDropdownField({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.isRequired = false,
    this.errorText,
  });

  final String label;
  final T? value;
  final List<_SelectOption<T>> options;
  final ValueChanged<T?> onChanged;
  final bool isRequired;
  final String? errorText;

  @override
  Widget build(BuildContext context) {
    final selected = options.any((option) => option.value == value)
        ? value
        : options.isEmpty
        ? null
        : options.first.value;

    return LayoutBuilder(
      builder: (context, constraints) {
        final optionWidth = constraints.maxWidth > 56
            ? constraints.maxWidth - 56
            : constraints.maxWidth;
        return DropdownButtonFormField<T>(
          initialValue: selected,
          isExpanded: true,
          menuMaxHeight: 320,
          borderRadius: BorderRadius.circular(8),
          decoration: _fieldDecoration(
            label,
            isRequired: isRequired,
            errorText: errorText,
          ),
          items: [
            for (final option in options)
              DropdownMenuItem<T>(
                value: option.value,
                child: _DropdownOptionText(
                  option.label,
                  maxWidth: optionWidth,
                  isPlaceholder:
                      option.value == '' || option.value == 'unknown',
                ),
              ),
          ],
          selectedItemBuilder: (context) => [
            for (final option in options)
              _DropdownOptionText(
                option.label,
                isPlaceholder: option.value == '' || option.value == 'unknown',
              ),
          ],
          onChanged: onChanged,
        );
      },
    );
  }
}

class _DropdownOptionText extends StatelessWidget {
  const _DropdownOptionText(
    this.text, {
    this.maxWidth,
    this.isPlaceholder = false,
  });

  final String text;
  final double? maxWidth;
  final bool isPlaceholder;

  @override
  Widget build(BuildContext context) {
    final label = Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: isPlaceholder
          ? _personFormHintTextStyle
          : _personFormValueStyle(context),
    );
    return Align(
      alignment: Alignment.centerLeft,
      child: maxWidth == null ? label : SizedBox(width: maxWidth, child: label),
    );
  }
}

class _PersonOptionDropdown extends StatelessWidget {
  const _PersonOptionDropdown({
    required this.label,
    required this.value,
    required this.options,
    required this.onChanged,
    this.isRequired = false,
  });

  final String label;
  final String value;
  final List<PersonOption> options;
  final ValueChanged<String?> onChanged;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    final selected = options.any((option) => option.code == value)
        ? value
        : options.first.code;
    return _BoundedDropdownField<String>(
      label: label,
      isRequired: isRequired,
      value: selected,
      options: [
        for (final option in options)
          _SelectOption(value: option.code, label: option.label),
      ],
      onChanged: onChanged,
    );
  }
}

class _SpecialPopulationLayout extends StatelessWidget {
  const _SpecialPopulationLayout({
    required this.civilAssistance,
    required this.disability,
    required this.specificIdentity,
  });

  final Widget civilAssistance;
  final Widget disability;
  final Widget specificIdentity;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              civilAssistance,
              _SpecialPopulationDivider(color: colorScheme.outlineVariant),
              disability,
              _SpecialPopulationDivider(color: colorScheme.outlineVariant),
              specificIdentity,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(right: 18),
                child: civilAssistance,
              ),
            ),
            Expanded(
              flex: 2,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  border: Border.symmetric(
                    vertical: BorderSide(color: colorScheme.outlineVariant),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 18),
                  child: disability,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Padding(
                padding: const EdgeInsets.only(left: 18),
                child: specificIdentity,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _SpecialPopulationDivider extends StatelessWidget {
  const _SpecialPopulationDivider({required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 16),
      child: Divider(height: 1, color: color),
    );
  }
}

class _SpecialPopulationGroup extends StatelessWidget {
  const _SpecialPopulationGroup({
    required this.title,
    required this.icon,
    required this.tone,
    required this.child,
  });

  final String title;
  final IconData icon;
  final _SpecialPopulationTone tone;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final toneColor = switch (tone) {
      _SpecialPopulationTone.assistance ||
      _SpecialPopulationTone.disability ||
      _SpecialPopulationTone.identity => colorScheme.primary,
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: 32,
          child: Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: toneColor.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Icon(icon, size: 17, color: toneColor),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        child,
      ],
    );
  }
}

enum _SpecialPopulationTone { assistance, disability, identity }

class _SpecialPopulationGrid extends StatelessWidget {
  const _SpecialPopulationGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const spacing = 10.0;
        final columns = constraints.maxWidth >= 320 ? 2 : 1;
        final itemWidth =
            (constraints.maxWidth - spacing * (columns - 1)) / columns;
        return Wrap(
          spacing: spacing,
          runSpacing: spacing,
          children: [
            for (final child in children)
              SizedBox(width: itemWidth, child: child),
          ],
        );
      },
    );
  }
}

class _CivilAssistanceSelector extends StatelessWidget {
  const _CivilAssistanceSelector({
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return _BoundedDropdownField<String>(
      label: '救助类型',
      value: PersonOptions.normalizeCivilAssistanceType(value),
      options: [
        for (final option in PersonOptions.civilAssistanceTypes)
          _SelectOption(value: option.code, label: option.label),
      ],
      onChanged: (value) => onChanged(value ?? 'none'),
    );
  }
}

class _SpecificIdentitySelector extends StatelessWidget {
  const _SpecificIdentitySelector({
    required this.value,
    required this.onChanged,
  });

  final String value;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    final normalized = PersonOptions.normalizeSpecificIdentity(value);
    return _BoundedDropdownField<String>(
      label: '身份类型',
      value: normalized,
      options: [
        for (final option in PersonOptions.specificIdentities)
          _SelectOption(value: option.code, label: option.label),
      ],
      onChanged: (value) =>
          onChanged(PersonOptions.normalizeSpecificIdentity(value)),
    );
  }
}

class _TextOptionDropdown extends StatefulWidget {
  const _TextOptionDropdown({
    required this.controller,
    required this.options,
    required this.label,
    this.isRequired = false,
    this.errorText,
    this.onChanged,
  });

  final TextEditingController controller;
  final List<String> options;
  final String label;
  final bool isRequired;
  final String? errorText;
  final ValueChanged<String>? onChanged;

  @override
  State<_TextOptionDropdown> createState() => _TextOptionDropdownState();
}

class _TextOptionDropdownState extends State<_TextOptionDropdown> {
  @override
  Widget build(BuildContext context) {
    final current = widget.controller.text.trim();
    final values = <String>['', ...widget.options];
    if (current.isNotEmpty && !values.contains(current)) {
      values.add(current);
    }

    return _BoundedDropdownField<String>(
      label: widget.label,
      isRequired: widget.isRequired,
      errorText: widget.errorText,
      value: current.isEmpty ? '' : current,
      options: [
        const _SelectOption(value: '', label: '未填写'),
        for (final value in values.where((value) => value.isNotEmpty))
          _SelectOption(value: value, label: value),
      ],
      onChanged: (value) {
        final nextValue = value ?? '';
        setState(() => widget.controller.text = nextValue);
        widget.onChanged?.call(nextValue);
      },
    );
  }
}

class _RemarkField extends StatelessWidget {
  const _RemarkField({required this.controller});

  final TextEditingController controller;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border.all(color: colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.edit_note_rounded,
                  size: 18,
                  color: colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Text(
                  '备注',
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSurface,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: controller,
              minLines: 2,
              maxLines: 6,
              style: _personFormValueStyle(context),
              decoration: InputDecoration(
                hintText: '记录走访核验、特殊说明、待补材料等',
                hintStyle: _personFormHintTextStyle,
                filled: true,
                fillColor: colorScheme.surfaceContainerLowest,
                border: const OutlineInputBorder(
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FormErrorBanner extends StatelessWidget {
  const _FormErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            Icon(Icons.error_outline_rounded, color: colorScheme.error),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: colorScheme.onErrorContainer),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PersonScaffold extends StatelessWidget {
  const _PersonScaffold({
    required this.title,
    required this.child,
    this.actions = const [],
  });

  final String title;
  final Widget child;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final isCreate = title.contains('新增');
    final isEdit = title.contains('编辑');
    return WorkbenchPageScaffold(
      title: title,
      description: isCreate
          ? '录入人员身份、归属关系和业务信息。'
          : isEdit
          ? '修改人员档案并保留完整变更记录。'
          : '查看人员录入信息、标签与年度业务记录。',
      type: WorkbenchPageType.detail,
      parentLabel: '人员管理',
      onBack: () {
        if (context.canPop()) {
          context.pop();
        } else {
          context.go('/app/people');
        }
      },
      backTooltip: context.canPop() ? '返回上一页' : '返回人员管理',
      secondaryActions: actions,
      children: [child],
    );
  }
}

class _PersonProfileView extends ConsumerStatefulWidget {
  const _PersonProfileView({required this.person});

  final PersonDetail person;

  @override
  ConsumerState<_PersonProfileView> createState() => _PersonProfileViewState();
}

class _PersonProfileViewState extends ConsumerState<_PersonProfileView> {
  var _showIdCardNumber = false;
  var _showPhoneNumber = false;

  @override
  Widget build(BuildContext context) {
    final person = widget.person;
    final writeContext = ref.watch(currentWriteContextProvider);
    final packagePath = ref.watch(packageSessionControllerProvider).packagePath;
    final attachmentId = person.photoAttachmentId;
    final photoBytes =
        writeContext != null && packagePath != null && attachmentId != null
        ? ref
              .read(attachmentServiceProvider)
              .readAttachmentBytes(
                writeContext,
                packageDirectory: Directory(packagePath),
                attachmentId: attachmentId,
              )
        : null;
    final householdId = person.householdId;
    final household = householdId == null
        ? null
        : ref.watch(householdDetailProvider(householdId));

    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerLowest,
        border: Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        borderRadius: BorderRadius.circular(6),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(5),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProfileDocumentHeader(person: person),
            _ProfileSection(
              title: '一、基本信息',
              subtitle: '身份与证件登记',
              icon: Icons.badge_outlined,
              child: _ProfileIdentityContent(
                person: person,
                photoBytes: photoBytes,
                showIdCardNumber: _showIdCardNumber,
                onToggleIdCardNumber: () =>
                    setState(() => _showIdCardNumber = !_showIdCardNumber),
              ),
            ),
            _ProfileSection(
              title: '二、归属与状态',
              subtitle: '行政归属、人口状态与联系方式',
              icon: Icons.assignment_ind_outlined,
              child: _ProfileAttributeGrid(
                children: [
                  _ProfileAttributeItem(
                    icon: Icons.location_city_outlined,
                    label: '所属村',
                    value: person.villageName,
                  ),
                  _ProfileAttributeItem(
                    icon: Icons.people_outline_rounded,
                    label: '人口状态',
                    value: PersonOptions.populationStatusLabel(
                      person.populationStatus,
                    ),
                  ),
                  _ProfileAttributeItem(
                    icon: Icons.home_outlined,
                    label: '居住状态',
                    value: PersonOptions.residenceStatusLabel(
                      person.residenceStatus,
                    ),
                  ),
                  _ProfileAttributeItem(
                    icon: Icons.work_outline_rounded,
                    label: '就业状态',
                    value: PersonOptions.employmentStatusLabel(
                      person.employmentStatus,
                    ),
                  ),
                  _ProfileAttributeItem(
                    icon: Icons.phone_outlined,
                    label: '联系电话',
                    value: _showPhoneNumber
                        ? person.contactPhone
                        : _maskPhoneNumber(person.contactPhone),
                    trailing: _cleanValue(person.contactPhone) == null
                        ? null
                        : _SensitiveVisibilityButton(
                            visible: _showPhoneNumber,
                            fieldLabel: '联系电话',
                            onPressed: () => setState(
                              () => _showPhoneNumber = !_showPhoneNumber,
                            ),
                          ),
                  ),
                  if (PersonAgeRules.isDeceased(person.populationStatus) ||
                      _cleanValue(person.deathDate) != null)
                    _ProfileAttributeItem(
                      icon: Icons.event_busy_outlined,
                      label: '死亡日期',
                      value: person.deathDate,
                    ),
                ],
              ),
            ),
            _ProfileSection(
              title: '三、特殊群体',
              subtitle: '救助、残疾与特定身份',
              icon: Icons.diversity_1_outlined,
              child: _ProfileSpecialPopulationContent(person: person),
            ),
            _ProfileSection(
              title: '四、家庭关系',
              subtitle: '家庭归属与当前成员',
              icon: Icons.family_restroom_rounded,
              child: _ProfileFamilyContent(
                person: person,
                household: household,
              ),
            ),
            _ProfileSection(
              title: '五、地址与备注',
              subtitle: '户籍、现住址与补充说明',
              icon: Icons.map_outlined,
              child: _ProfileAddressContent(person: person),
            ),
            _ProfileSection(
              title: '六、相关业务',
              subtitle: '关联标签及医保、社保年度记录',
              icon: Icons.fact_check_outlined,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _TagsSection(person: person),
                  const Divider(height: 28),
                  _AnnualHistorySection(person: person),
                ],
              ),
            ),
            _ProfileDocumentFooter(person: person),
          ],
        ),
      ),
    );
  }
}

class _ProfileDocumentHeader extends StatelessWidget {
  const _ProfileDocumentHeader({required this.person});

  final PersonDetail person;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(
          top: BorderSide(color: colorScheme.primary, width: 4),
          bottom: BorderSide(color: colorScheme.outlineVariant),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 16, 14, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: colorScheme.primary.withValues(alpha: 0.1),
                        border: Border.all(color: colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: SizedBox.square(
                        dimension: 40,
                        child: Icon(
                          Icons.assignment_ind_outlined,
                          size: 21,
                          color: colorScheme.primary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SelectableText(
                            person.name,
                            style: textTheme.titleLarge?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '个人信息登记表',
                            style: textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                Wrap(
                  spacing: 20,
                  runSpacing: 8,
                  children: [
                    _ProfileHeaderFact(
                      icon: Icons.location_city_outlined,
                      label: '所属村',
                      value: person.villageName,
                    ),
                    _ProfileHeaderFact(
                      icon: Icons.people_outline_rounded,
                      label: '人口状态',
                      value: PersonOptions.populationStatusLabel(
                        person.populationStatus,
                      ),
                    ),
                    _ProfileHeaderFact(
                      icon: Icons.home_outlined,
                      label: '居住状态',
                      value: PersonOptions.residenceStatusLabel(
                        person.residenceStatus,
                      ),
                    ),
                    _ProfileHeaderFact(
                      icon: Icons.family_restroom_outlined,
                      label: '家庭归属',
                      value: _cleanValue(person.householdNo) ?? '未加入家庭',
                    ),
                  ],
                ),
              ],
            );
            final archiveMeta = Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                _ProfileRecordStatus(status: person.status),
                const SizedBox(height: 9),
                Text(
                  '最近更新  ${_formatProfileDateTime(person.updatedAt)}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '档案版本  ${person.objectVersion}',
                  style: textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    letterSpacing: 0,
                  ),
                ),
              ],
            );
            if (constraints.maxWidth < 700) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  identity,
                  const SizedBox(height: 13),
                  Divider(height: 1, color: colorScheme.outlineVariant),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _ProfileRecordStatus(status: person.status),
                      const Spacer(),
                      Text(
                        '更新 ${_formatProfileDateTime(person.updatedAt)}',
                        style: textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          letterSpacing: 0,
                        ),
                      ),
                    ],
                  ),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: identity),
                const SizedBox(width: 24),
                archiveMeta,
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ProfileHeaderFact extends StatelessWidget {
  const _ProfileHeaderFact({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 15, color: colorScheme.primary),
        const SizedBox(width: 5),
        Text(
          '$label  ',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w600,
            letterSpacing: 0,
          ),
        ),
        Text(
          value,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurface,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }
}

class _ProfileRecordStatus extends StatelessWidget {
  const _ProfileRecordStatus({required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final active = status == 'active';
    final color = active
        ? Theme.of(context).colorScheme.primary
        : const Color(0xFF8A6534);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.32)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              active ? Icons.verified_outlined : Icons.pause_circle_outline,
              size: 15,
              color: color,
            ),
            const SizedBox(width: 5),
            Text(
              '档案${_personRecordStatusLabel(status)}',
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProfileIdentityContent extends StatelessWidget {
  const _ProfileIdentityContent({
    required this.person,
    required this.photoBytes,
    required this.showIdCardNumber,
    required this.onToggleIdCardNumber,
  });

  final PersonDetail person;
  final Future<Uint8List>? photoBytes;
  final bool showIdCardNumber;
  final VoidCallback onToggleIdCardNumber;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final details = _ProfileIdentitySummary(
      person: person,
      showIdCardNumber: showIdCardNumber,
      onToggleIdCardNumber: onToggleIdCardNumber,
    );
    final photo = Column(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        _ProfilePhoto(photoBytes: photoBytes),
        const SizedBox(height: 7),
        Text(
          '个人头像',
          style: Theme.of(context).textTheme.labelMedium?.copyWith(
            color: colorScheme.onSurfaceVariant,
            fontWeight: FontWeight.w700,
            letterSpacing: 0,
          ),
        ),
      ],
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [photo, const SizedBox(height: 16), details],
          );
        }
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(width: 128, child: photo),
            const SizedBox(width: 20),
            Expanded(child: details),
          ],
        );
      },
    );
  }
}

class _ProfileIdentitySummary extends StatelessWidget {
  const _ProfileIdentitySummary({
    required this.person,
    required this.showIdCardNumber,
    required this.onToggleIdCardNumber,
  });

  final PersonDetail person;
  final bool showIdCardNumber;
  final VoidCallback onToggleIdCardNumber;

  @override
  Widget build(BuildContext context) {
    return _ProfileAttributeGrid(
      children: [
        _ProfileAttributeItem(
          icon: Icons.person_outline_rounded,
          label: '姓名',
          value: person.name,
        ),
        _ProfileAttributeItem(
          icon: Icons.history_rounded,
          label: '曾用名',
          value: person.formerName,
        ),
        _ProfileAttributeItem(
          icon: Icons.wc_rounded,
          label: '性别',
          value: person.gender,
        ),
        _ProfileAttributeItem(
          icon: Icons.language_rounded,
          label: '民族',
          value: person.ethnicity,
        ),
        _ProfileAttributeItem(
          icon: Icons.contact_page_outlined,
          label: '身份证号',
          value: showIdCardNumber
              ? person.idCardNo
              : _maskIdCardNumber(person.idCardNo),
          trailing: _cleanValue(person.idCardNo) == null
              ? null
              : _SensitiveVisibilityButton(
                  visible: showIdCardNumber,
                  fieldLabel: '身份证号',
                  onPressed: onToggleIdCardNumber,
                ),
        ),
        _ProfileAttributeItem(
          icon: Icons.cake_outlined,
          label: '出生日期',
          value: person.birthDate,
        ),
        _ProfileAttributeItem(
          icon: Icons.school_outlined,
          label: '文化程度',
          value: PersonOptions.educationLevelLabel(person.educationLevel),
        ),
        _ProfileAttributeItem(
          icon: Icons.favorite_border_rounded,
          label: '婚姻状况',
          value: PersonOptions.maritalStatusLabel(person.maritalStatus),
        ),
        _ProfileAttributeItem(
          icon: Icons.account_balance_outlined,
          label: '政治面貌',
          value: person.politicalStatus,
        ),
      ],
    );
  }
}

class _ProfileAttributeGrid extends StatelessWidget {
  const _ProfileAttributeGrid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 900
            ? 3
            : constraints.maxWidth >= 520
            ? 2
            : 1;
        final rowCount = (children.length + columns - 1) ~/ columns;
        return Table(
          border: TableBorder.all(color: colorScheme.outlineVariant),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (var row = 0; row < rowCount; row++)
              TableRow(
                children: [
                  for (var column = 0; column < columns; column++)
                    row * columns + column < children.length
                        ? children[row * columns + column]
                        : const SizedBox(height: 46),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _ProfileAttributeItem extends StatelessWidget {
  const _ProfileAttributeItem({
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String? value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cleaned = _cleanValue(value);
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 46),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 98,
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainer,
                border: Border(
                  right: BorderSide(color: colorScheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Icon(icon, size: 16, color: colorScheme.primary),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      label,
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: SelectableText(
                        cleaned ?? '未登记',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: cleaned == null
                              ? colorScheme.onSurfaceVariant
                              : colorScheme.onSurface,
                          fontWeight: FontWeight.w600,
                          height: 1.35,
                          letterSpacing: 0,
                        ),
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 4),
                      trailing!,
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SensitiveVisibilityButton extends StatelessWidget {
  const _SensitiveVisibilityButton({
    required this.visible,
    required this.fieldLabel,
    required this.onPressed,
  });

  final bool visible;
  final String fieldLabel;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: visible ? '隐藏$fieldLabel' : '显示$fieldLabel',
      onPressed: onPressed,
      icon: Icon(
        visible ? Icons.visibility_off_outlined : Icons.visibility_outlined,
        size: 16,
      ),
      style: IconButton.styleFrom(
        minimumSize: const Size.square(28),
        maximumSize: const Size.square(28),
        padding: EdgeInsets.zero,
        foregroundColor: Theme.of(context).colorScheme.onSurfaceVariant,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
    );
  }
}

class _ProfileAddressContent extends StatelessWidget {
  const _ProfileAddressContent({required this.person});

  final PersonDetail person;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final registeredAddress = _ProfileLongTextRow(
          icon: Icons.home_work_outlined,
          label: '户籍地址',
          value: person.registeredAddress,
        );
        final currentAddress = _ProfileLongTextRow(
          icon: Icons.location_on_outlined,
          label: '现住址',
          value: person.currentAddress,
        );
        final remark = _ProfileLongTextRow(
          icon: Icons.notes_rounded,
          label: '备注',
          value: person.remark,
        );
        final addressRows = constraints.maxWidth >= 720
            ? IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: registeredAddress),
                    VerticalDivider(
                      width: 1,
                      color: Theme.of(context).colorScheme.outlineVariant,
                    ),
                    Expanded(child: currentAddress),
                  ],
                ),
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  registeredAddress,
                  const Divider(height: 1),
                  currentAddress,
                ],
              );
        return DecoratedBox(
          decoration: BoxDecoration(
            border: Border.all(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [addressRows, const Divider(height: 1), remark],
          ),
        );
      },
    );
  }
}

class _ProfileSpecialPopulationContent extends StatelessWidget {
  const _ProfileSpecialPopulationContent({required this.person});

  final PersonDetail person;

  @override
  Widget build(BuildContext context) {
    final disabilityType = PersonOptions.disabilityTypeLabel(
      person.disabilityType,
    );
    final disabilityLevel = PersonOptions.disabilityLevelLabel(
      person.disabilityLevel,
    );
    final disabilitySummary = disabilityType == '无'
        ? disabilityLevel
        : disabilityLevel == '无'
        ? disabilityType
        : '$disabilityType（$disabilityLevel）';
    return _ProfileAttributeGrid(
      children: [
        _ProfileAttributeItem(
          icon: Icons.volunteer_activism_outlined,
          label: '民政救助',
          value: PersonOptions.civilAssistanceTypeLabel(
            person.civilAssistanceType,
          ),
        ),
        _ProfileAttributeItem(
          icon: Icons.accessible_forward_outlined,
          label: '残疾情况',
          value: disabilitySummary,
        ),
        _ProfileAttributeItem(
          icon: Icons.badge_outlined,
          label: '特定身份',
          value: PersonOptions.specificIdentityLabel(person.specificIdentity),
        ),
      ],
    );
  }
}

class _ProfileLongTextRow extends StatelessWidget {
  const _ProfileLongTextRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final cleaned = _cleanValue(value);
    final missing = cleaned == null;
    final valueWidget = SelectableText(
      cleaned ?? '未登记',
      style: textTheme.bodyMedium?.copyWith(
        color: missing ? colorScheme.onSurfaceVariant : colorScheme.onSurface,
        fontWeight: missing ? FontWeight.w500 : FontWeight.w600,
        height: 1.55,
        letterSpacing: 0,
      ),
    );

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            width: 116,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
            decoration: BoxDecoration(
              color: colorScheme.surfaceContainer,
              border: Border(
                right: BorderSide(color: colorScheme.outlineVariant),
              ),
            ),
            child: Row(
              children: [
                Icon(icon, size: 17, color: colorScheme.primary),
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    label,
                    style: textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
              child: valueWidget,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfilePhoto extends StatelessWidget {
  const _ProfilePhoto({required this.photoBytes});

  final Future<Uint8List>? photoBytes;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return SizedBox(
      width: 116,
      height: 146,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainer,
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(8),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(7),
          child: photoBytes == null
              ? _photoPlaceholder(context)
              : FutureBuilder<Uint8List>(
                  future: photoBytes,
                  builder: (context, snapshot) {
                    if (snapshot.hasData) {
                      return Image.memory(
                        snapshot.data!,
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                        errorBuilder: (_, _, _) => _photoPlaceholder(context),
                      );
                    }
                    if (snapshot.hasError) return _photoPlaceholder(context);
                    return Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: colorScheme.secondary,
                      ),
                    );
                  },
                ),
        ),
      ),
    );
  }

  Widget _photoPlaceholder(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.person_outline_rounded,
            size: 42,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(height: 6),
          Text(
            '未登记头像',
            style: Theme.of(context).textTheme.labelSmall?.copyWith(
              color: Theme.of(context).colorScheme.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.child,
  });

  final String title;
  final String subtitle;
  final IconData icon;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainer,
            border: Border.all(color: colorScheme.outlineVariant),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              children: [
                Icon(icon, size: 18, color: colorScheme.primary),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: textTheme.titleSmall?.copyWith(
                    color: colorScheme.primary,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.all(14), child: child),
      ],
    );
  }
}

class _ProfileFamilyContent extends StatelessWidget {
  const _ProfileFamilyContent({required this.person, required this.household});

  final PersonDetail person;
  final AsyncValue<HouseholdDetail?>? household;

  @override
  Widget build(BuildContext context) {
    final householdValue = household;
    if (householdValue == null) {
      return const _ProfileAttributeGrid(
        children: [
          _ProfileAttributeItem(
            icon: Icons.home_work_outlined,
            label: '家庭状态',
            value: '未加入家庭',
          ),
        ],
      );
    }

    return householdValue.when(
      data: (item) {
        if (item == null) {
          return const _ProfileEmptyState(
            icon: Icons.home_work_outlined,
            message: '关联家庭不存在或已删除',
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ProfileAttributeGrid(
              children: [
                _ProfileAttributeItem(
                  icon: Icons.numbers_rounded,
                  label: '户号',
                  value: item.householdNo,
                ),
                _ProfileAttributeItem(
                  icon: Icons.account_tree_outlined,
                  label: '本人关系',
                  value: person.relationToHead,
                ),
                _ProfileAttributeItem(
                  icon: Icons.groups_outlined,
                  label: '家庭人数',
                  value: '${item.members.length} 人',
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '当前家庭成员',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => context.go('/app/households/${item.id}'),
                  icon: const Icon(Icons.open_in_new_rounded, size: 17),
                  label: const Text('打开家庭档案'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _HouseholdMemberArchiveTable(
              members: item.members,
              currentPersonId: person.id,
            ),
          ],
        );
      },
      loading: () => const _ProfileLoadingState(message: '正在读取家庭成员'),
      error: (error, stackTrace) =>
          _ProfileErrorState(message: '家庭成员读取失败：$error'),
    );
  }
}

class _HouseholdMemberArchiveTable extends StatelessWidget {
  const _HouseholdMemberArchiveTable({
    required this.members,
    required this.currentPersonId,
  });

  final List<HouseholdMember> members;
  final String currentPersonId;

  @override
  Widget build(BuildContext context) {
    if (members.isEmpty) {
      return const _ProfileEmptyState(
        icon: Icons.group_off_outlined,
        message: '暂无家庭成员',
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 620) {
          return DecoratedBox(
            decoration: BoxDecoration(
              border: Border.all(
                color: Theme.of(context).colorScheme.outlineVariant,
              ),
            ),
            child: Column(
              children: [
                for (var index = 0; index < members.length; index++) ...[
                  _HouseholdMemberCompactRow(
                    member: members[index],
                    isCurrent: members[index].personId == currentPersonId,
                  ),
                  if (index < members.length - 1) const Divider(height: 1),
                ],
              ],
            ),
          );
        }

        final colorScheme = Theme.of(context).colorScheme;
        return Table(
          border: TableBorder.all(color: colorScheme.outlineVariant),
          columnWidths: const {
            0: FlexColumnWidth(1.6),
            1: FlexColumnWidth(1.2),
            2: FlexColumnWidth(1),
            3: FixedColumnWidth(44),
          },
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            TableRow(
              decoration: BoxDecoration(color: colorScheme.surfaceContainer),
              children: const [
                _HouseholdMemberTableCell(text: '姓名', isHeader: true),
                _HouseholdMemberTableCell(text: '与户主关系', isHeader: true),
                _HouseholdMemberTableCell(text: '家庭角色', isHeader: true),
                SizedBox(height: 34),
              ],
            ),
            for (final member in members)
              TableRow(
                children: [
                  _HouseholdMemberTableCell(
                    text: member.personId == currentPersonId
                        ? '${member.personName}（本人）'
                        : member.personName,
                    isEmphasized: member.personId == currentPersonId,
                  ),
                  _HouseholdMemberTableCell(text: member.relationToHead),
                  _HouseholdMemberTableCell(
                    text: member.isHouseholdHead ? '户主' : '成员',
                  ),
                  Center(
                    child: IconButton(
                      tooltip: '打开 ${member.personName} 的档案',
                      onPressed: member.personId == currentPersonId
                          ? null
                          : () =>
                                context.push('/app/people/${member.personId}'),
                      icon: const Icon(Icons.chevron_right_rounded, size: 20),
                      style: IconButton.styleFrom(
                        minimumSize: const Size.square(34),
                        maximumSize: const Size.square(34),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _HouseholdMemberTableCell extends StatelessWidget {
  const _HouseholdMemberTableCell({
    required this.text,
    this.isHeader = false,
    this.isEmphasized = false,
  });

  final String text;
  final bool isHeader;
  final bool isEmphasized;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      child: Text(
        text,
        style:
            (isHeader
                    ? Theme.of(context).textTheme.labelMedium
                    : Theme.of(context).textTheme.bodyMedium)
                ?.copyWith(
                  color: isHeader ? colorScheme.primary : colorScheme.onSurface,
                  fontWeight: isHeader || isEmphasized
                      ? FontWeight.w700
                      : FontWeight.w500,
                  letterSpacing: 0,
                ),
      ),
    );
  }
}

class _HouseholdMemberCompactRow extends StatelessWidget {
  const _HouseholdMemberCompactRow({
    required this.member,
    required this.isCurrent,
  });

  final HouseholdMember member;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    return ListTile(
      dense: true,
      minVerticalPadding: 4,
      visualDensity: const VisualDensity(vertical: -2),
      leading: Icon(
        member.isHouseholdHead
            ? Icons.star_outline_rounded
            : Icons.person_outline,
        color: Theme.of(context).colorScheme.primary,
      ),
      title: Text(
        isCurrent ? '${member.personName}（本人）' : member.personName,
        style: TextStyle(
          fontWeight: isCurrent ? FontWeight.w700 : FontWeight.w500,
        ),
      ),
      subtitle: Text(
        '${member.relationToHead} · ${member.isHouseholdHead ? '户主' : '成员'}',
      ),
      trailing: isCurrent ? null : const Icon(Icons.chevron_right_rounded),
      onTap: isCurrent
          ? null
          : () => context.push('/app/people/${member.personId}'),
    );
  }
}

class _ProfileDocumentFooter extends StatelessWidget {
  const _ProfileDocumentFooter({required this.person});

  final PersonDetail person;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodySmall?.copyWith(
      color: colorScheme.onSurfaceVariant,
      letterSpacing: 0,
    );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerLow,
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Wrap(
          spacing: 22,
          runSpacing: 6,
          children: [
            Text(
              '建档时间：${_formatProfileDateTime(person.createdAt)}',
              style: style,
            ),
            Text(
              '更新时间：${_formatProfileDateTime(person.updatedAt)}',
              style: style,
            ),
            Text('档案版本：${person.objectVersion}', style: style),
          ],
        ),
      ),
    );
  }
}

String? _cleanValue(String? value) {
  final cleaned = value?.trim();
  return cleaned == null || cleaned.isEmpty ? null : cleaned;
}

String? _maskIdCardNumber(String? value) {
  final cleaned = _cleanValue(value);
  if (cleaned == null) return null;
  return _maskMiddle(cleaned, leading: 6, trailing: 4);
}

String? _maskPhoneNumber(String? value) {
  final cleaned = _cleanValue(value);
  if (cleaned == null) return null;
  return _maskMiddle(cleaned, leading: 3, trailing: 4);
}

String _maskMiddle(
  String value, {
  required int leading,
  required int trailing,
}) {
  if (value.length <= leading + trailing) {
    return List.filled(value.length, '*').join();
  }
  final hiddenLength = value.length - leading - trailing;
  return '${value.substring(0, leading)}${List.filled(hiddenLength, '*').join()}${value.substring(value.length - trailing)}';
}

String _formatProfileDateTime(DateTime value) {
  final month = value.month.toString().padLeft(2, '0');
  final day = value.day.toString().padLeft(2, '0');
  final hour = value.hour.toString().padLeft(2, '0');
  final minute = value.minute.toString().padLeft(2, '0');
  return '${value.year}-$month-$day $hour:$minute';
}

String _personRecordStatusLabel(String value) {
  return switch (value) {
    'active' => '有效',
    'inactive' => '停用',
    'deleted' => '已删除',
    _ => value,
  };
}

class _JoinHouseholdDialog extends ConsumerStatefulWidget {
  const _JoinHouseholdDialog({required this.person});

  final PersonDetail person;

  @override
  ConsumerState<_JoinHouseholdDialog> createState() =>
      _JoinHouseholdDialogState();
}

class _JoinHouseholdDialogState extends ConsumerState<_JoinHouseholdDialog> {
  final _keywordController = TextEditingController();

  String? _householdId;
  String _relationToHead = HouseholdRelationOptions.defaultRelation;
  String? _error;
  var _isSaving = false;
  String? _appliedKeyword;
  var _page = 1;
  var _pageCursors = <HouseholdListCursor?>[null];

  HouseholdListQuery get _query => HouseholdListQuery(
    keyword: _appliedKeyword,
    villageId: widget.person.villageId,
    cursor: _pageCursors[_page - 1],
    page: _page,
    pageSize: 10,
  );

  @override
  void dispose() {
    _keywordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final households = ref.watch(householdSearchProvider(_query));
    return AlertDialog(
      title: Text('加入家庭 · ${widget.person.name}'),
      content: SizedBox(
        width: 520,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _keywordController,
                    textInputAction: TextInputAction.search,
                    onSubmitted: (_) => _applySearch(),
                    decoration: const InputDecoration(
                      labelText: '查找家庭',
                      hintText: '户号、户主姓名或地址',
                      prefixIcon: Icon(Icons.search_rounded, size: 20),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                SizedBox.square(
                  dimension: 40,
                  child: IconButton.filled(
                    tooltip: '查询',
                    onPressed: _applySearch,
                    icon: const Icon(Icons.search_rounded, size: 19),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            households.when(
              data: _buildHouseholdSelection,
              loading: () => const SizedBox(
                height: 148,
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (error, stackTrace) => ListTile(
                leading: const Icon(Icons.error_outline_rounded),
                title: const Text('家庭列表加载失败'),
                subtitle: Text('$error'),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _isSaving || _householdId == null ? null : _save,
          icon: const Icon(Icons.link_rounded),
          label: Text(_isSaving ? '关联中' : '确认关联'),
        ),
      ],
    );
  }

  Widget _buildHouseholdSelection(HouseholdListResult result) {
    final items = result.items;
    if (items.isEmpty) {
      _householdId = null;
      return ListTile(
        leading: const Icon(Icons.home_work_outlined),
        title: Text(_appliedKeyword == null ? '本村暂无可选家庭' : '未找到匹配家庭'),
        subtitle: Text(
          _appliedKeyword == null ? '请先在家庭管理中新建家庭。' : '请调整关键词后重新查询。',
        ),
      );
    }

    final selectedHousehold = items.firstWhere(
      (household) => household.id == _householdId,
      orElse: () => items.first,
    );
    _householdId = selectedHousehold.id;
    final relationOptions = HouseholdRelationOptions.selectable(
      allowHead: selectedHousehold.headName == null,
    );
    if (!relationOptions.contains(_relationToHead)) {
      _relationToHead = HouseholdRelationOptions.defaultRelation;
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('join-household-$_page-${selectedHousehold.id}'),
          initialValue: selectedHousehold.id,
          decoration: const InputDecoration(labelText: '选择家庭'),
          items: [
            for (final household in items)
              DropdownMenuItem(
                value: household.id,
                child: Text(
                  '户号 ${household.householdNo}'
                  '${household.headName == null ? '' : ' · 户主 ${household.headName}'}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: _isSaving
              ? null
              : (value) => setState(() {
                  _householdId = value;
                  _relationToHead = HouseholdRelationOptions.defaultRelation;
                }),
        ),
        const SizedBox(height: 12),
        DropdownButtonFormField<String>(
          key: ValueKey(
            'join-relation-${_householdId ?? 'none'}-$_relationToHead',
          ),
          initialValue: _relationToHead,
          decoration: const InputDecoration(labelText: '与户主关系'),
          items: [
            for (final relation in relationOptions)
              DropdownMenuItem(value: relation, child: Text(relation)),
          ],
          onChanged: _isSaving
              ? null
              : (value) => setState(
                  () => _relationToHead =
                      value ?? HouseholdRelationOptions.defaultRelation,
                ),
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: Text(
                '第 $_page 页 · 本页 ${items.length} 户',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            IconButton.outlined(
              tooltip: '上一页',
              onPressed: _page > 1 ? _goToPreviousPage : null,
              icon: const Icon(Icons.chevron_left_rounded, size: 20),
            ),
            const SizedBox(width: 8),
            IconButton.outlined(
              tooltip: '下一页',
              onPressed: result.hasMore && result.nextCursor != null
                  ? () => _goToNextPage(result.nextCursor!)
                  : null,
              icon: const Icon(Icons.chevron_right_rounded, size: 20),
            ),
          ],
        ),
        if (_error != null) ...[
          const SizedBox(height: 8),
          Align(
            alignment: Alignment.centerLeft,
            child: Text(
              _error!,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        ],
      ],
    );
  }

  void _applySearch() {
    final keyword = _keywordController.text.trim();
    setState(() {
      _appliedKeyword = keyword.isEmpty ? null : keyword;
      _householdId = null;
      _relationToHead = HouseholdRelationOptions.defaultRelation;
      _resetPagination();
    });
  }

  void _goToPreviousPage() {
    if (_page <= 1) return;
    setState(() {
      _page -= 1;
      _householdId = null;
      _relationToHead = HouseholdRelationOptions.defaultRelation;
    });
  }

  void _goToNextPage(HouseholdListCursor cursor) {
    setState(() {
      if (_pageCursors.length > _page) {
        _pageCursors[_page] = cursor;
        _pageCursors = _pageCursors.take(_page + 1).toList();
      } else {
        _pageCursors.add(cursor);
      }
      _page += 1;
      _householdId = null;
      _relationToHead = HouseholdRelationOptions.defaultRelation;
    });
  }

  void _resetPagination() {
    _page = 1;
    _pageCursors = <HouseholdListCursor?>[null];
  }

  Future<void> _save() async {
    final writeContext = ref.read(currentWriteContextProvider);
    final householdId = _householdId;
    if (writeContext == null || householdId == null) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      await ref
          .read(householdServiceProvider)
          .addMember(
            writeContext,
            AddHouseholdMemberInput(
              householdId: householdId,
              personId: widget.person.id,
              relationToHead: _relationToHead,
              isHouseholdHead: _relationToHead == HouseholdRelationOptions.head,
            ),
          );
      ref.invalidate(householdSearchProvider);
      ref.invalidate(householdDetailProvider(householdId));
      ref.invalidate(peopleListProvider);
      ref.invalidate(personDetailProvider(widget.person.id));
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (mounted) {
        setState(() {
          _isSaving = false;
          _error = '$error';
        });
      }
    }
  }
}

class _TagsSection extends ConsumerWidget {
  const _TagsSection({required this.person});

  final PersonDetail person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final assignments = ref.watch(personTagAssignmentsProvider(person.id));
    return _ProfileBusinessBlock(
      title: '关联标签',
      action: WorkbenchPageAction.secondary(
        onPressed: () => _openTagsDialog(context, ref),
        icon: Icons.checklist_rounded,
        label: '选择标签',
      ),
      child: assignments.when(
        data: (items) {
          if (items.isEmpty) {
            return const _ProfileEmptyState(
              icon: Icons.label_off_outlined,
              message: '暂未关联标签',
            );
          }
          final grouped = <String, List<PersonTagAssignment>>{};
          for (final item in items) {
            grouped.putIfAbsent(item.category, () => []).add(item);
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (var index = 0; index < grouped.entries.length; index++) ...[
                if (index > 0) const SizedBox(height: 14),
                _TagCategoryGroup(entry: grouped.entries.elementAt(index)),
              ],
            ],
          );
        },
        loading: () => const _ProfileLoadingState(message: '正在读取关联标签'),
        error: (error, stackTrace) =>
            _ProfileErrorState(message: '标签读取失败：$error'),
      ),
    );
  }

  Future<void> _openTagsDialog(BuildContext context, WidgetRef ref) async {
    await showDialog<void>(
      context: context,
      builder: (context) => _PersonTagsDialog(person: person),
    );
    ref.invalidate(personTagAssignmentsProvider(person.id));
  }
}

class _ProfileBusinessBlock extends StatelessWidget {
  const _ProfileBusinessBlock({
    required this.title,
    required this.action,
    required this.child,
  });

  final String title;
  final Widget action;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0,
                ),
              ),
            ),
            const SizedBox(width: 10),
            action,
          ],
        ),
        const SizedBox(height: 10),
        child,
      ],
    );
  }
}

class _TagCategoryGroup extends StatelessWidget {
  const _TagCategoryGroup({required this.entry});

  final MapEntry<String, List<PersonTagAssignment>> entry;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = _tagCategoryColor(entry.key, colorScheme.primary);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Container(
              width: 4,
              height: 16,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            const SizedBox(width: 7),
            Text(
              entry.key,
              style: Theme.of(context).textTheme.labelLarge?.copyWith(
                color: color,
                fontWeight: FontWeight.w800,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              '${entry.value.length} 项',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final item in entry.value)
              _TagBadge(
                label: item.year == null
                    ? item.name
                    : '${item.name} · ${item.year}',
                color: color,
              ),
          ],
        ),
      ],
    );
  }
}

class _TagBadge extends StatelessWidget {
  const _TagBadge({required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.08),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.label_outline_rounded, size: 15, color: color),
            const SizedBox(width: 5),
            Text(
              label,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _tagCategoryColor(String category, Color fallback) {
  return switch (category) {
    '重点人群' => const Color(0xFFA45143),
    '保障标签' => const Color(0xFFB17024),
    '就业标签' => const Color(0xFF356D8C),
    '服务标签' => const Color(0xFF2E7D73),
    '自定义' => const Color(0xFF6A5F9E),
    _ => fallback,
  };
}

class _PersonTagsDialog extends ConsumerStatefulWidget {
  const _PersonTagsDialog({required this.person});

  final PersonDetail person;

  @override
  ConsumerState<_PersonTagsDialog> createState() => _PersonTagsDialogState();
}

class _PersonTagsDialogState extends ConsumerState<_PersonTagsDialog> {
  var _tags = const <TagItem>[];
  var _originalAssignments = const <String, PersonTagAssignment>{};
  var _selectedTagIds = <String>{};
  var _isLoading = true;
  var _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  Widget build(BuildContext context) {
    final groupedTags = <String, List<TagItem>>{};
    for (final tag in _tags) {
      groupedTags.putIfAbsent(tag.category, () => []).add(tag);
    }
    return AlertDialog(
      title: Text('选择人员标签 · ${widget.person.name}'),
      content: SizedBox(
        width: 640,
        child: _isLoading
            ? const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            : SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            '可选标签',
                            style: Theme.of(context).textTheme.titleSmall
                                ?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 0,
                                ),
                          ),
                        ),
                        Text(
                          '已选择 ${_selectedTagIds.length} 项',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.primary,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    if (_tags.isEmpty)
                      ListTile(
                        leading: const Icon(Icons.label_off_outlined),
                        title: const Text('全局标签库暂无可选标签'),
                        trailing: TextButton.icon(
                          onPressed: () {
                            Navigator.of(context).pop();
                            context.go('/app/settings/tags');
                          },
                          icon: const Icon(Icons.open_in_new_rounded, size: 17),
                          label: const Text('打开标签库'),
                        ),
                      )
                    else
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 360),
                        child: ListView(
                          shrinkWrap: true,
                          children: [
                            for (final entry in groupedTags.entries) ...[
                              _TagDialogCategoryHeader(
                                label: entry.key,
                                count: entry.value.length,
                              ),
                              for (final tag in entry.value)
                                CheckboxListTile(
                                  value: _selectedTagIds.contains(tag.id),
                                  title: Text(
                                    tag.name,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                      letterSpacing: 0,
                                    ),
                                  ),
                                  secondary: Icon(
                                    Icons.label_outline_rounded,
                                    color: _tagCategoryColor(
                                      tag.category,
                                      Theme.of(context).colorScheme.primary,
                                    ),
                                  ),
                                  dense: true,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(7),
                                  ),
                                  selectedTileColor: _tagCategoryColor(
                                    tag.category,
                                    Theme.of(context).colorScheme.primary,
                                  ).withValues(alpha: 0.06),
                                  selected: _selectedTagIds.contains(tag.id),
                                  controlAffinity:
                                      ListTileControlAffinity.trailing,
                                  onChanged: _isSaving
                                      ? null
                                      : (selected) {
                                          setState(() {
                                            if (selected ?? false) {
                                              _selectedTagIds.add(tag.id);
                                            } else {
                                              _selectedTagIds.remove(tag.id);
                                            }
                                          });
                                        },
                                ),
                              const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                    if (_error != null) ...[
                      const SizedBox(height: 12),
                      Text(
                        _error!,
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
      ),
      actions: [
        TextButton(
          onPressed: _isSaving ? null : () => Navigator.of(context).pop(),
          child: const Text('取消'),
        ),
        FilledButton.icon(
          onPressed: _isLoading || _isSaving ? null : _save,
          icon: const Icon(Icons.save_rounded),
          label: Text(_isSaving ? '保存中' : '保存'),
        ),
      ],
    );
  }

  Future<void> _load() async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final service = ref.read(tagServiceProvider);
      final tags = await service.listActiveTags(writeContext);
      final assignments = await service.listPersonTags(
        writeContext,
        widget.person.id,
      );
      final originalAssignments = {
        for (final assignment in assignments) assignment.tagId: assignment,
      };
      if (!mounted) return;
      setState(() {
        _tags = tags;
        _originalAssignments = originalAssignments;
        _selectedTagIds = originalAssignments.keys.toSet();
        _isLoading = false;
        _isSaving = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _isSaving = false;
        _error = '$error';
      });
    }
  }

  Future<void> _save() async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    setState(() {
      _isSaving = true;
      _error = null;
    });
    try {
      final service = ref.read(tagServiceProvider);
      final selected = _selectedTagIds.toSet();
      for (final tagId in selected) {
        if (_originalAssignments.containsKey(tagId)) continue;
        await service.assignTagToPerson(
          writeContext,
          AssignPersonTagInput(personId: widget.person.id, tagId: tagId),
        );
      }
      for (final assignment in _originalAssignments.values) {
        if (selected.contains(assignment.tagId)) continue;
        await service.removePersonTag(
          writeContext,
          assignmentId: assignment.id,
        );
      }
      ref.invalidate(personTagAssignmentsProvider(widget.person.id));
      ref.invalidate(activeTagsProvider);
      if (mounted) Navigator.of(context).pop();
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isSaving = false;
        _error = '$error';
      });
    }
  }
}

class _TagDialogCategoryHeader extends StatelessWidget {
  const _TagDialogCategoryHeader({required this.label, required this.count});

  final String label;
  final int count;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final color = _tagCategoryColor(label, colorScheme.primary);
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 10, 8, 5),
      child: Row(
        children: [
          Container(
            width: 4,
            height: 15,
            decoration: BoxDecoration(
              color: color,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: color,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
          const Spacer(),
          Text(
            '$count 项',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              letterSpacing: 0,
            ),
          ),
        ],
      ),
    );
  }
}

class _AnnualHistorySection extends ConsumerWidget {
  const _AnnualHistorySection({required this.person});

  final PersonDetail person;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final records = ref.watch(personAnnualRecordsProvider(person.id));
    final currentYear = DateTime.now().year;
    final hasCurrentYearRecord =
        records.valueOrNull?.any((item) => item.year == currentYear) ?? false;
    return _ProfileBusinessBlock(
      title: '年度业务记录（最近 3 年）',
      action: hasCurrentYearRecord
          ? const SizedBox.shrink()
          : WorkbenchPageAction.secondary(
              onPressed: () => _openAnnualDialog(context, ref, currentYear),
              icon: Icons.add_rounded,
              label: '维护 $currentYear 年',
            ),
      child: records.when(
        data: (items) {
          if (items.isEmpty) {
            return const _ProfileEmptyState(
              icon: Icons.event_note_outlined,
              message: '暂未登记医保或社保年度记录',
            );
          }
          final recentItems = items.take(3).toList();
          return Column(
            children: [
              for (var index = 0; index < recentItems.length; index++) ...[
                if (index > 0) const SizedBox(height: 12),
                _AnnualRecordRow(
                  item: recentItems[index],
                  summary: _annualSummary(recentItems[index]),
                  onOpen: () =>
                      _openAnnualDialog(context, ref, recentItems[index].year),
                ),
              ],
            ],
          );
        },
        loading: () => const _ProfileLoadingState(message: '正在读取年度记录'),
        error: (error, stackTrace) =>
            _ProfileErrorState(message: '年度记录读取失败：$error'),
      ),
    );
  }

  Future<void> _openAnnualDialog(
    BuildContext context,
    WidgetRef ref,
    int year,
  ) async {
    final writeContext = ref.read(currentWriteContextProvider);
    if (writeContext == null) return;
    try {
      final record = await ref
          .read(annualServiceProvider)
          .getPersonAnnualRecord(writeContext, personId: person.id, year: year);
      if (!context.mounted) return;
      await showDialog<void>(
        context: context,
        builder: (context) => AnnualEditDialog(record: record),
      );
      ref.invalidate(personAnnualRecordsProvider(person.id));
    } catch (error) {
      if (!context.mounted) return;
      AppNotifications.error('年度记录打开失败：$error');
    }
  }

  String _annualSummary(PersonAnnualRecordSet item) {
    final medical =
        '医保：${AnnualRecordOptions.statusLabel(item.medicalRecord?.status)}';
    final social = item.socialSecurityRecords.isEmpty
        ? '社保：未录入'
        : '社保：${item.socialSecurityRecords.map((record) => '${record.securityType} ${AnnualRecordOptions.statusLabel(record.status)}').join('；')}';
    return '$medical · $social';
  }
}

class _AnnualRecordRow extends StatelessWidget {
  const _AnnualRecordRow({
    required this.item,
    required this.summary,
    required this.onOpen,
  });

  final PersonAnnualRecordSet item;
  final String summary;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '${item.year} 年年度业务，$summary',
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colorScheme.surfaceContainerLowest,
          border: Border.all(color: colorScheme.outlineVariant),
          borderRadius: BorderRadius.circular(6),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(5),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainer,
                  border: Border(
                    bottom: BorderSide(color: colorScheme.outlineVariant),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_month_outlined,
                        size: 18,
                        color: colorScheme.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${item.year} 年',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0,
                              ),
                        ),
                      ),
                      Text(
                        '${item.socialSecurityRecords.length} 项社保记录',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                          letterSpacing: 0,
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: onOpen,
                        icon: const Icon(Icons.edit_note_rounded, size: 18),
                        label: Text('维护 ${item.year} 年'),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size(0, 36),
                          padding: const EdgeInsets.symmetric(horizontal: 10),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: _AnnualMedicalDetails(record: item.medicalRecord),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: _AnnualSocialSecurityDetails(
                  records: item.socialSecurityRecords,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AnnualMedicalDetails extends StatelessWidget {
  const _AnnualMedicalDetails({required this.record});

  final MedicalRecord? record;

  @override
  Widget build(BuildContext context) {
    final item = record;
    final fields = [
      _AnnualDetailField(
        label: '参保状态',
        value: AnnualRecordOptions.statusLabel(item?.status),
      ),
      _AnnualDetailField(
        label: '缴费日期',
        value: _annualDisplayValue(item?.paidAt),
      ),
      _AnnualDetailField(
        label: '缴费金额',
        value: _annualAmount(item?.amountCents),
      ),
      _AnnualDetailField(
        label: '缴费地点',
        value: _annualDisplayValue(item?.paymentPlace),
      ),
      _AnnualDetailField(
        label: '免缴原因',
        value: _annualDisplayValue(item?.exemptReason),
      ),
      _AnnualDetailField(
        label: '证明材料',
        value: item?.proofAttachmentId == null ? '未上传' : '已上传',
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _AnnualRecordGroupTitle(
          icon: Icons.medical_services_outlined,
          title: '医疗保险',
        ),
        const SizedBox(height: 9),
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth >= 760
              ? _AnnualMedicalWideTable(fields: fields)
              : _AnnualMedicalCompactTable(fields: fields),
        ),
      ],
    );
  }
}

class _AnnualMedicalWideTable extends StatelessWidget {
  const _AnnualMedicalWideTable({required this.fields});

  final List<_AnnualDetailField> fields;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Table(
      border: TableBorder.all(color: colorScheme.outlineVariant),
      columnWidths: const {
        0: FlexColumnWidth(1),
        1: FlexColumnWidth(1),
        2: FlexColumnWidth(1),
        3: FlexColumnWidth(1.2),
        4: FlexColumnWidth(1.4),
        5: FlexColumnWidth(0.9),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(color: colorScheme.surfaceContainer),
          children: [
            for (final field in fields)
              _AnnualTableCell(text: field.label, isHeader: true),
          ],
        ),
        TableRow(
          children: [
            for (final field in fields) _AnnualTableCell(text: field.value),
          ],
        ),
      ],
    );
  }
}

class _AnnualMedicalCompactTable extends StatelessWidget {
  const _AnnualMedicalCompactTable({required this.fields});

  final List<_AnnualDetailField> fields;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Table(
      border: TableBorder.all(color: colorScheme.outlineVariant),
      columnWidths: const {0: FixedColumnWidth(104), 1: FlexColumnWidth()},
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        for (final field in fields)
          TableRow(
            children: [
              DecoratedBox(
                decoration: BoxDecoration(color: colorScheme.surfaceContainer),
                child: _AnnualTableCell(text: field.label, isHeader: true),
              ),
              _AnnualTableCell(text: field.value),
            ],
          ),
      ],
    );
  }
}

class _AnnualSocialSecurityDetails extends StatelessWidget {
  const _AnnualSocialSecurityDetails({required this.records});

  final List<SocialSecurityRecord> records;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _AnnualRecordGroupTitle(
          icon: Icons.account_balance_outlined,
          title: '社会保险',
          trailing: null,
        ),
        const SizedBox(height: 9),
        if (records.isEmpty)
          Text(
            '未录入',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
              letterSpacing: 0,
            ),
          )
        else
          LayoutBuilder(
            builder: (context, constraints) {
              if (constraints.maxWidth >= 760) {
                return _AnnualSocialSecurityTable(records: records);
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var index = 0; index < records.length; index++) ...[
                    if (index > 0) const Divider(height: 18),
                    _AnnualSocialSecurityCompact(record: records[index]),
                  ],
                ],
              );
            },
          ),
      ],
    );
  }
}

class _AnnualRecordGroupTitle extends StatelessWidget {
  const _AnnualRecordGroupTitle({
    required this.icon,
    required this.title,
    this.trailing,
  });

  final IconData icon;
  final String title;
  final String? trailing;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 17, color: colorScheme.primary),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            title,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: colorScheme.onSurface,
              fontWeight: FontWeight.w800,
              letterSpacing: 0,
            ),
          ),
        ),
        if (trailing != null)
          Text(
            trailing!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
              letterSpacing: 0,
            ),
          ),
      ],
    );
  }
}

class _AnnualDetailField {
  const _AnnualDetailField({required this.label, required this.value});

  final String label;
  final String value;
}

class _AnnualDetailGrid extends StatelessWidget {
  const _AnnualDetailGrid({required this.fields, this.maxColumns = 3});

  final List<_AnnualDetailField> fields;
  final int maxColumns;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final responsiveColumns = constraints.maxWidth >= 820
            ? 3
            : constraints.maxWidth >= 480
            ? 2
            : 1;
        final columns = responsiveColumns > maxColumns
            ? maxColumns
            : responsiveColumns;
        final rows = (fields.length + columns - 1) ~/ columns;
        return Table(
          border: TableBorder.all(color: colorScheme.outlineVariant),
          defaultVerticalAlignment: TableCellVerticalAlignment.middle,
          children: [
            for (var row = 0; row < rows; row++)
              TableRow(
                children: [
                  for (var column = 0; column < columns; column++)
                    row * columns + column < fields.length
                        ? _AnnualDetailCell(
                            field: fields[row * columns + column],
                          )
                        : const SizedBox(height: 52),
                ],
              ),
          ],
        );
      },
    );
  }
}

class _AnnualDetailCell extends StatelessWidget {
  const _AnnualDetailCell({required this.field});

  final _AnnualDetailField field;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 52),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              field.label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
            const SizedBox(height: 3),
            SelectableText(
              field.value,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurface,
                fontWeight: FontWeight.w600,
                height: 1.3,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AnnualSocialSecurityTable extends StatelessWidget {
  const _AnnualSocialSecurityTable({required this.records});

  final List<SocialSecurityRecord> records;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Table(
      border: TableBorder.all(color: colorScheme.outlineVariant),
      columnWidths: const {
        0: FlexColumnWidth(1.5),
        1: FlexColumnWidth(1),
        2: FlexColumnWidth(1.2),
        3: FlexColumnWidth(1.2),
        4: FlexColumnWidth(1.7),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      children: [
        TableRow(
          decoration: BoxDecoration(color: colorScheme.surfaceContainer),
          children: const [
            _AnnualTableCell(text: '险种', isHeader: true),
            _AnnualTableCell(text: '状态', isHeader: true),
            _AnnualTableCell(text: '缴纳地', isHeader: true),
            _AnnualTableCell(text: '缴费来源', isHeader: true),
            _AnnualTableCell(text: '备注', isHeader: true),
          ],
        ),
        for (final record in records)
          TableRow(
            children: [
              _AnnualTableCell(text: record.securityType, isEmphasized: true),
              _AnnualTableCell(
                text: AnnualRecordOptions.statusLabel(record.status),
              ),
              _AnnualTableCell(text: _annualDisplayValue(record.paymentPlace)),
              _AnnualTableCell(text: _annualDisplayValue(record.paymentSource)),
              _AnnualTableCell(text: _annualDisplayValue(record.remark)),
            ],
          ),
      ],
    );
  }
}

class _AnnualTableCell extends StatelessWidget {
  const _AnnualTableCell({
    required this.text,
    this.isHeader = false,
    this.isEmphasized = false,
  });

  final String text;
  final bool isHeader;
  final bool isEmphasized;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      child: Text(
        text,
        style:
            (isHeader
                    ? Theme.of(context).textTheme.labelMedium
                    : Theme.of(context).textTheme.bodySmall)
                ?.copyWith(
                  color: isHeader ? colorScheme.primary : colorScheme.onSurface,
                  fontWeight: isHeader || isEmphasized
                      ? FontWeight.w700
                      : FontWeight.w500,
                  height: 1.35,
                  letterSpacing: 0,
                ),
      ),
    );
  }
}

class _AnnualSocialSecurityCompact extends StatelessWidget {
  const _AnnualSocialSecurityCompact({required this.record});

  final SocialSecurityRecord record;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                record.securityType,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                ),
              ),
            ),
            Text(
              AnnualRecordOptions.statusLabel(record.status),
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 0,
              ),
            ),
          ],
        ),
        const SizedBox(height: 7),
        _AnnualDetailGrid(
          maxColumns: 2,
          fields: [
            _AnnualDetailField(
              label: '缴纳地',
              value: _annualDisplayValue(record.paymentPlace),
            ),
            _AnnualDetailField(
              label: '缴费来源',
              value: _annualDisplayValue(record.paymentSource),
            ),
            _AnnualDetailField(
              label: '备注',
              value: _annualDisplayValue(record.remark),
            ),
          ],
        ),
      ],
    );
  }
}

String _annualDisplayValue(String? value) {
  final cleaned = value?.trim();
  return cleaned == null || cleaned.isEmpty ? '未登记' : cleaned;
}

String _annualAmount(int? amountCents) {
  if (amountCents == null) return '未登记';
  return '¥${(amountCents / 100).toStringAsFixed(2)}';
}

class _ProfileEmptyState extends StatelessWidget {
  const _ProfileEmptyState({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, color: colorScheme.onSurfaceVariant),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              message,
              style: TextStyle(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProfileLoadingState extends StatelessWidget {
  const _ProfileLoadingState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Text(message),
        ],
      ),
    );
  }
}

class _ProfileErrorState extends StatelessWidget {
  const _ProfileErrorState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.error_outline_rounded,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(width: 9),
          Expanded(child: Text(message)),
        ],
      ),
    );
  }
}
