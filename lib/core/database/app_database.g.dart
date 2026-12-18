// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $CollegesTable extends Colleges with TableInfo<$CollegesTable, College> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $CollegesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _logoPathMeta = const VerificationMeta(
    'logoPath',
  );
  @override
  late final GeneratedColumn<String> logoPath = GeneratedColumn<String>(
    'logo_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addressMeta = const VerificationMeta(
    'address',
  );
  @override
  late final GeneratedColumn<String> address = GeneratedColumn<String>(
    'address',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    name,
    logoPath,
    address,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'colleges';
  @override
  VerificationContext validateIntegrity(
    Insertable<College> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('logo_path')) {
      context.handle(
        _logoPathMeta,
        logoPath.isAcceptableOrUnknown(data['logo_path']!, _logoPathMeta),
      );
    }
    if (data.containsKey('address')) {
      context.handle(
        _addressMeta,
        address.isAcceptableOrUnknown(data['address']!, _addressMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  College map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return College(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      logoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}logo_path'],
      ),
      address: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}address'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $CollegesTable createAlias(String alias) {
    return $CollegesTable(attachedDatabase, alias);
  }
}

class College extends DataClass implements Insertable<College> {
  final int id;
  final String name;
  final String? logoPath;
  final String address;
  final DateTime updatedAt;
  const College({
    required this.id,
    required this.name,
    this.logoPath,
    required this.address,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['name'] = Variable<String>(name);
    if (!nullToAbsent || logoPath != null) {
      map['logo_path'] = Variable<String>(logoPath);
    }
    map['address'] = Variable<String>(address);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  CollegesCompanion toCompanion(bool nullToAbsent) {
    return CollegesCompanion(
      id: Value(id),
      name: Value(name),
      logoPath: logoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(logoPath),
      address: Value(address),
      updatedAt: Value(updatedAt),
    );
  }

  factory College.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return College(
      id: serializer.fromJson<int>(json['id']),
      name: serializer.fromJson<String>(json['name']),
      logoPath: serializer.fromJson<String?>(json['logoPath']),
      address: serializer.fromJson<String>(json['address']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'name': serializer.toJson<String>(name),
      'logoPath': serializer.toJson<String?>(logoPath),
      'address': serializer.toJson<String>(address),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  College copyWith({
    int? id,
    String? name,
    Value<String?> logoPath = const Value.absent(),
    String? address,
    DateTime? updatedAt,
  }) => College(
    id: id ?? this.id,
    name: name ?? this.name,
    logoPath: logoPath.present ? logoPath.value : this.logoPath,
    address: address ?? this.address,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  College copyWithCompanion(CollegesCompanion data) {
    return College(
      id: data.id.present ? data.id.value : this.id,
      name: data.name.present ? data.name.value : this.name,
      logoPath: data.logoPath.present ? data.logoPath.value : this.logoPath,
      address: data.address.present ? data.address.value : this.address,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('College(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('logoPath: $logoPath, ')
          ..write('address: $address, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, name, logoPath, address, updatedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is College &&
          other.id == this.id &&
          other.name == this.name &&
          other.logoPath == this.logoPath &&
          other.address == this.address &&
          other.updatedAt == this.updatedAt);
}

class CollegesCompanion extends UpdateCompanion<College> {
  final Value<int> id;
  final Value<String> name;
  final Value<String?> logoPath;
  final Value<String> address;
  final Value<DateTime> updatedAt;
  const CollegesCompanion({
    this.id = const Value.absent(),
    this.name = const Value.absent(),
    this.logoPath = const Value.absent(),
    this.address = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  CollegesCompanion.insert({
    this.id = const Value.absent(),
    required String name,
    this.logoPath = const Value.absent(),
    this.address = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : name = Value(name);
  static Insertable<College> custom({
    Expression<int>? id,
    Expression<String>? name,
    Expression<String>? logoPath,
    Expression<String>? address,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (name != null) 'name': name,
      if (logoPath != null) 'logo_path': logoPath,
      if (address != null) 'address': address,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  CollegesCompanion copyWith({
    Value<int>? id,
    Value<String>? name,
    Value<String?>? logoPath,
    Value<String>? address,
    Value<DateTime>? updatedAt,
  }) {
    return CollegesCompanion(
      id: id ?? this.id,
      name: name ?? this.name,
      logoPath: logoPath ?? this.logoPath,
      address: address ?? this.address,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (logoPath.present) {
      map['logo_path'] = Variable<String>(logoPath.value);
    }
    if (address.present) {
      map['address'] = Variable<String>(address.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('CollegesCompanion(')
          ..write('id: $id, ')
          ..write('name: $name, ')
          ..write('logoPath: $logoPath, ')
          ..write('address: $address, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $StudentsTable extends Students with TableInfo<$StudentsTable, Student> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $StudentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _pinMeta = const VerificationMeta('pin');
  @override
  late final GeneratedColumn<String> pin = GeneratedColumn<String>(
    'pin',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _yearMeta = const VerificationMeta('year');
  @override
  late final GeneratedColumn<String> year = GeneratedColumn<String>(
    'year',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _branchMeta = const VerificationMeta('branch');
  @override
  late final GeneratedColumn<String> branch = GeneratedColumn<String>(
    'branch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _classSectionMeta = const VerificationMeta(
    'classSection',
  );
  @override
  late final GeneratedColumn<String> classSection = GeneratedColumn<String>(
    'class_section',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _parentPhoneMeta = const VerificationMeta(
    'parentPhone',
  );
  @override
  late final GeneratedColumn<String> parentPhone = GeneratedColumn<String>(
    'parent_phone',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _consentMeta = const VerificationMeta(
    'consent',
  );
  @override
  late final GeneratedColumn<bool> consent = GeneratedColumn<bool>(
    'consent',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("consent" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _photoPathMeta = const VerificationMeta(
    'photoPath',
  );
  @override
  late final GeneratedColumn<String> photoPath = GeneratedColumn<String>(
    'photo_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    pin,
    name,
    year,
    branch,
    classSection,
    parentPhone,
    consent,
    photoPath,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'students';
  @override
  VerificationContext validateIntegrity(
    Insertable<Student> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('pin')) {
      context.handle(
        _pinMeta,
        pin.isAcceptableOrUnknown(data['pin']!, _pinMeta),
      );
    } else if (isInserting) {
      context.missing(_pinMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('year')) {
      context.handle(
        _yearMeta,
        year.isAcceptableOrUnknown(data['year']!, _yearMeta),
      );
    }
    if (data.containsKey('branch')) {
      context.handle(
        _branchMeta,
        branch.isAcceptableOrUnknown(data['branch']!, _branchMeta),
      );
    }
    if (data.containsKey('class_section')) {
      context.handle(
        _classSectionMeta,
        classSection.isAcceptableOrUnknown(
          data['class_section']!,
          _classSectionMeta,
        ),
      );
    }
    if (data.containsKey('parent_phone')) {
      context.handle(
        _parentPhoneMeta,
        parentPhone.isAcceptableOrUnknown(
          data['parent_phone']!,
          _parentPhoneMeta,
        ),
      );
    }
    if (data.containsKey('consent')) {
      context.handle(
        _consentMeta,
        consent.isAcceptableOrUnknown(data['consent']!, _consentMeta),
      );
    }
    if (data.containsKey('photo_path')) {
      context.handle(
        _photoPathMeta,
        photoPath.isAcceptableOrUnknown(data['photo_path']!, _photoPathMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Student map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Student(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      pin: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pin'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      year: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}year'],
      )!,
      branch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}branch'],
      )!,
      classSection: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}class_section'],
      )!,
      parentPhone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}parent_phone'],
      )!,
      consent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}consent'],
      )!,
      photoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_path'],
      ),
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $StudentsTable createAlias(String alias) {
    return $StudentsTable(attachedDatabase, alias);
  }
}

class Student extends DataClass implements Insertable<Student> {
  final int id;
  final String pin;
  final String name;
  final String year;
  final String branch;
  final String classSection;
  final String parentPhone;
  final bool consent;
  final String? photoPath;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Student({
    required this.id,
    required this.pin,
    required this.name,
    required this.year,
    required this.branch,
    required this.classSection,
    required this.parentPhone,
    required this.consent,
    this.photoPath,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['pin'] = Variable<String>(pin);
    map['name'] = Variable<String>(name);
    map['year'] = Variable<String>(year);
    map['branch'] = Variable<String>(branch);
    map['class_section'] = Variable<String>(classSection);
    map['parent_phone'] = Variable<String>(parentPhone);
    map['consent'] = Variable<bool>(consent);
    if (!nullToAbsent || photoPath != null) {
      map['photo_path'] = Variable<String>(photoPath);
    }
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  StudentsCompanion toCompanion(bool nullToAbsent) {
    return StudentsCompanion(
      id: Value(id),
      pin: Value(pin),
      name: Value(name),
      year: Value(year),
      branch: Value(branch),
      classSection: Value(classSection),
      parentPhone: Value(parentPhone),
      consent: Value(consent),
      photoPath: photoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(photoPath),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Student.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Student(
      id: serializer.fromJson<int>(json['id']),
      pin: serializer.fromJson<String>(json['pin']),
      name: serializer.fromJson<String>(json['name']),
      year: serializer.fromJson<String>(json['year']),
      branch: serializer.fromJson<String>(json['branch']),
      classSection: serializer.fromJson<String>(json['classSection']),
      parentPhone: serializer.fromJson<String>(json['parentPhone']),
      consent: serializer.fromJson<bool>(json['consent']),
      photoPath: serializer.fromJson<String?>(json['photoPath']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'pin': serializer.toJson<String>(pin),
      'name': serializer.toJson<String>(name),
      'year': serializer.toJson<String>(year),
      'branch': serializer.toJson<String>(branch),
      'classSection': serializer.toJson<String>(classSection),
      'parentPhone': serializer.toJson<String>(parentPhone),
      'consent': serializer.toJson<bool>(consent),
      'photoPath': serializer.toJson<String?>(photoPath),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Student copyWith({
    int? id,
    String? pin,
    String? name,
    String? year,
    String? branch,
    String? classSection,
    String? parentPhone,
    bool? consent,
    Value<String?> photoPath = const Value.absent(),
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Student(
    id: id ?? this.id,
    pin: pin ?? this.pin,
    name: name ?? this.name,
    year: year ?? this.year,
    branch: branch ?? this.branch,
    classSection: classSection ?? this.classSection,
    parentPhone: parentPhone ?? this.parentPhone,
    consent: consent ?? this.consent,
    photoPath: photoPath.present ? photoPath.value : this.photoPath,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Student copyWithCompanion(StudentsCompanion data) {
    return Student(
      id: data.id.present ? data.id.value : this.id,
      pin: data.pin.present ? data.pin.value : this.pin,
      name: data.name.present ? data.name.value : this.name,
      year: data.year.present ? data.year.value : this.year,
      branch: data.branch.present ? data.branch.value : this.branch,
      classSection: data.classSection.present
          ? data.classSection.value
          : this.classSection,
      parentPhone: data.parentPhone.present
          ? data.parentPhone.value
          : this.parentPhone,
      consent: data.consent.present ? data.consent.value : this.consent,
      photoPath: data.photoPath.present ? data.photoPath.value : this.photoPath,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Student(')
          ..write('id: $id, ')
          ..write('pin: $pin, ')
          ..write('name: $name, ')
          ..write('year: $year, ')
          ..write('branch: $branch, ')
          ..write('classSection: $classSection, ')
          ..write('parentPhone: $parentPhone, ')
          ..write('consent: $consent, ')
          ..write('photoPath: $photoPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    pin,
    name,
    year,
    branch,
    classSection,
    parentPhone,
    consent,
    photoPath,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Student &&
          other.id == this.id &&
          other.pin == this.pin &&
          other.name == this.name &&
          other.year == this.year &&
          other.branch == this.branch &&
          other.classSection == this.classSection &&
          other.parentPhone == this.parentPhone &&
          other.consent == this.consent &&
          other.photoPath == this.photoPath &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class StudentsCompanion extends UpdateCompanion<Student> {
  final Value<int> id;
  final Value<String> pin;
  final Value<String> name;
  final Value<String> year;
  final Value<String> branch;
  final Value<String> classSection;
  final Value<String> parentPhone;
  final Value<bool> consent;
  final Value<String?> photoPath;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const StudentsCompanion({
    this.id = const Value.absent(),
    this.pin = const Value.absent(),
    this.name = const Value.absent(),
    this.year = const Value.absent(),
    this.branch = const Value.absent(),
    this.classSection = const Value.absent(),
    this.parentPhone = const Value.absent(),
    this.consent = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  StudentsCompanion.insert({
    this.id = const Value.absent(),
    required String pin,
    required String name,
    this.year = const Value.absent(),
    this.branch = const Value.absent(),
    this.classSection = const Value.absent(),
    this.parentPhone = const Value.absent(),
    this.consent = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : pin = Value(pin),
       name = Value(name);
  static Insertable<Student> custom({
    Expression<int>? id,
    Expression<String>? pin,
    Expression<String>? name,
    Expression<String>? year,
    Expression<String>? branch,
    Expression<String>? classSection,
    Expression<String>? parentPhone,
    Expression<bool>? consent,
    Expression<String>? photoPath,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (pin != null) 'pin': pin,
      if (name != null) 'name': name,
      if (year != null) 'year': year,
      if (branch != null) 'branch': branch,
      if (classSection != null) 'class_section': classSection,
      if (parentPhone != null) 'parent_phone': parentPhone,
      if (consent != null) 'consent': consent,
      if (photoPath != null) 'photo_path': photoPath,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  StudentsCompanion copyWith({
    Value<int>? id,
    Value<String>? pin,
    Value<String>? name,
    Value<String>? year,
    Value<String>? branch,
    Value<String>? classSection,
    Value<String>? parentPhone,
    Value<bool>? consent,
    Value<String?>? photoPath,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return StudentsCompanion(
      id: id ?? this.id,
      pin: pin ?? this.pin,
      name: name ?? this.name,
      year: year ?? this.year,
      branch: branch ?? this.branch,
      classSection: classSection ?? this.classSection,
      parentPhone: parentPhone ?? this.parentPhone,
      consent: consent ?? this.consent,
      photoPath: photoPath ?? this.photoPath,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (pin.present) {
      map['pin'] = Variable<String>(pin.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (year.present) {
      map['year'] = Variable<String>(year.value);
    }
    if (branch.present) {
      map['branch'] = Variable<String>(branch.value);
    }
    if (classSection.present) {
      map['class_section'] = Variable<String>(classSection.value);
    }
    if (parentPhone.present) {
      map['parent_phone'] = Variable<String>(parentPhone.value);
    }
    if (consent.present) {
      map['consent'] = Variable<bool>(consent.value);
    }
    if (photoPath.present) {
      map['photo_path'] = Variable<String>(photoPath.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('StudentsCompanion(')
          ..write('id: $id, ')
          ..write('pin: $pin, ')
          ..write('name: $name, ')
          ..write('year: $year, ')
          ..write('branch: $branch, ')
          ..write('classSection: $classSection, ')
          ..write('parentPhone: $parentPhone, ')
          ..write('consent: $consent, ')
          ..write('photoPath: $photoPath, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $ExamsTable extends Exams with TableInfo<$ExamsTable, Exam> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExamsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways('UNIQUE'),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _typeMeta = const VerificationMeta('type');
  @override
  late final GeneratedColumn<String> type = GeneratedColumn<String>(
    'type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('Internal'),
  );
  static const VerificationMeta _subjectMeta = const VerificationMeta(
    'subject',
  );
  @override
  late final GeneratedColumn<String> subject = GeneratedColumn<String>(
    'subject',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _examDateMeta = const VerificationMeta(
    'examDate',
  );
  @override
  late final GeneratedColumn<DateTime> examDate = GeneratedColumn<DateTime>(
    'exam_date',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionCountMeta = const VerificationMeta(
    'questionCount',
  );
  @override
  late final GeneratedColumn<int> questionCount = GeneratedColumn<int>(
    'question_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _optionCountMeta = const VerificationMeta(
    'optionCount',
  );
  @override
  late final GeneratedColumn<int> optionCount = GeneratedColumn<int>(
    'option_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _setCountMeta = const VerificationMeta(
    'setCount',
  );
  @override
  late final GeneratedColumn<int> setCount = GeneratedColumn<int>(
    'set_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _codeTypeMeta = const VerificationMeta(
    'codeType',
  );
  @override
  late final GeneratedColumn<String> codeType = GeneratedColumn<String>(
    'code_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('qr'),
  );
  static const VerificationMeta _includePhotoMeta = const VerificationMeta(
    'includePhoto',
  );
  @override
  late final GeneratedColumn<bool> includePhoto = GeneratedColumn<bool>(
    'include_photo',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("include_photo" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _layoutVersionMeta = const VerificationMeta(
    'layoutVersion',
  );
  @override
  late final GeneratedColumn<int> layoutVersion = GeneratedColumn<int>(
    'layout_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(1),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('draft'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    code,
    name,
    type,
    subject,
    examDate,
    questionCount,
    optionCount,
    setCount,
    codeType,
    includePhoto,
    layoutVersion,
    status,
    createdAt,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exams';
  @override
  VerificationContext validateIntegrity(
    Insertable<Exam> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('type')) {
      context.handle(
        _typeMeta,
        type.isAcceptableOrUnknown(data['type']!, _typeMeta),
      );
    }
    if (data.containsKey('subject')) {
      context.handle(
        _subjectMeta,
        subject.isAcceptableOrUnknown(data['subject']!, _subjectMeta),
      );
    } else if (isInserting) {
      context.missing(_subjectMeta);
    }
    if (data.containsKey('exam_date')) {
      context.handle(
        _examDateMeta,
        examDate.isAcceptableOrUnknown(data['exam_date']!, _examDateMeta),
      );
    } else if (isInserting) {
      context.missing(_examDateMeta);
    }
    if (data.containsKey('question_count')) {
      context.handle(
        _questionCountMeta,
        questionCount.isAcceptableOrUnknown(
          data['question_count']!,
          _questionCountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_questionCountMeta);
    }
    if (data.containsKey('option_count')) {
      context.handle(
        _optionCountMeta,
        optionCount.isAcceptableOrUnknown(
          data['option_count']!,
          _optionCountMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_optionCountMeta);
    }
    if (data.containsKey('set_count')) {
      context.handle(
        _setCountMeta,
        setCount.isAcceptableOrUnknown(data['set_count']!, _setCountMeta),
      );
    }
    if (data.containsKey('code_type')) {
      context.handle(
        _codeTypeMeta,
        codeType.isAcceptableOrUnknown(data['code_type']!, _codeTypeMeta),
      );
    }
    if (data.containsKey('include_photo')) {
      context.handle(
        _includePhotoMeta,
        includePhoto.isAcceptableOrUnknown(
          data['include_photo']!,
          _includePhotoMeta,
        ),
      );
    }
    if (data.containsKey('layout_version')) {
      context.handle(
        _layoutVersionMeta,
        layoutVersion.isAcceptableOrUnknown(
          data['layout_version']!,
          _layoutVersionMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Exam map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Exam(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      type: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}type'],
      )!,
      subject: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}subject'],
      )!,
      examDate: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}exam_date'],
      )!,
      questionCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}question_count'],
      )!,
      optionCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}option_count'],
      )!,
      setCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}set_count'],
      )!,
      codeType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code_type'],
      )!,
      includePhoto: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}include_photo'],
      )!,
      layoutVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}layout_version'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ExamsTable createAlias(String alias) {
    return $ExamsTable(attachedDatabase, alias);
  }
}

class Exam extends DataClass implements Insertable<Exam> {
  final int id;
  final String code;
  final String name;
  final String type;
  final String subject;
  final DateTime examDate;
  final int questionCount;
  final int optionCount;
  final int setCount;
  final String codeType;
  final bool includePhoto;
  final int layoutVersion;
  final String status;
  final DateTime createdAt;
  final DateTime updatedAt;
  const Exam({
    required this.id,
    required this.code,
    required this.name,
    required this.type,
    required this.subject,
    required this.examDate,
    required this.questionCount,
    required this.optionCount,
    required this.setCount,
    required this.codeType,
    required this.includePhoto,
    required this.layoutVersion,
    required this.status,
    required this.createdAt,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['code'] = Variable<String>(code);
    map['name'] = Variable<String>(name);
    map['type'] = Variable<String>(type);
    map['subject'] = Variable<String>(subject);
    map['exam_date'] = Variable<DateTime>(examDate);
    map['question_count'] = Variable<int>(questionCount);
    map['option_count'] = Variable<int>(optionCount);
    map['set_count'] = Variable<int>(setCount);
    map['code_type'] = Variable<String>(codeType);
    map['include_photo'] = Variable<bool>(includePhoto);
    map['layout_version'] = Variable<int>(layoutVersion);
    map['status'] = Variable<String>(status);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    return map;
  }

  ExamsCompanion toCompanion(bool nullToAbsent) {
    return ExamsCompanion(
      id: Value(id),
      code: Value(code),
      name: Value(name),
      type: Value(type),
      subject: Value(subject),
      examDate: Value(examDate),
      questionCount: Value(questionCount),
      optionCount: Value(optionCount),
      setCount: Value(setCount),
      codeType: Value(codeType),
      includePhoto: Value(includePhoto),
      layoutVersion: Value(layoutVersion),
      status: Value(status),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
    );
  }

  factory Exam.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Exam(
      id: serializer.fromJson<int>(json['id']),
      code: serializer.fromJson<String>(json['code']),
      name: serializer.fromJson<String>(json['name']),
      type: serializer.fromJson<String>(json['type']),
      subject: serializer.fromJson<String>(json['subject']),
      examDate: serializer.fromJson<DateTime>(json['examDate']),
      questionCount: serializer.fromJson<int>(json['questionCount']),
      optionCount: serializer.fromJson<int>(json['optionCount']),
      setCount: serializer.fromJson<int>(json['setCount']),
      codeType: serializer.fromJson<String>(json['codeType']),
      includePhoto: serializer.fromJson<bool>(json['includePhoto']),
      layoutVersion: serializer.fromJson<int>(json['layoutVersion']),
      status: serializer.fromJson<String>(json['status']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'code': serializer.toJson<String>(code),
      'name': serializer.toJson<String>(name),
      'type': serializer.toJson<String>(type),
      'subject': serializer.toJson<String>(subject),
      'examDate': serializer.toJson<DateTime>(examDate),
      'questionCount': serializer.toJson<int>(questionCount),
      'optionCount': serializer.toJson<int>(optionCount),
      'setCount': serializer.toJson<int>(setCount),
      'codeType': serializer.toJson<String>(codeType),
      'includePhoto': serializer.toJson<bool>(includePhoto),
      'layoutVersion': serializer.toJson<int>(layoutVersion),
      'status': serializer.toJson<String>(status),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
    };
  }

  Exam copyWith({
    int? id,
    String? code,
    String? name,
    String? type,
    String? subject,
    DateTime? examDate,
    int? questionCount,
    int? optionCount,
    int? setCount,
    String? codeType,
    bool? includePhoto,
    int? layoutVersion,
    String? status,
    DateTime? createdAt,
    DateTime? updatedAt,
  }) => Exam(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    type: type ?? this.type,
    subject: subject ?? this.subject,
    examDate: examDate ?? this.examDate,
    questionCount: questionCount ?? this.questionCount,
    optionCount: optionCount ?? this.optionCount,
    setCount: setCount ?? this.setCount,
    codeType: codeType ?? this.codeType,
    includePhoto: includePhoto ?? this.includePhoto,
    layoutVersion: layoutVersion ?? this.layoutVersion,
    status: status ?? this.status,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  Exam copyWithCompanion(ExamsCompanion data) {
    return Exam(
      id: data.id.present ? data.id.value : this.id,
      code: data.code.present ? data.code.value : this.code,
      name: data.name.present ? data.name.value : this.name,
      type: data.type.present ? data.type.value : this.type,
      subject: data.subject.present ? data.subject.value : this.subject,
      examDate: data.examDate.present ? data.examDate.value : this.examDate,
      questionCount: data.questionCount.present
          ? data.questionCount.value
          : this.questionCount,
      optionCount: data.optionCount.present
          ? data.optionCount.value
          : this.optionCount,
      setCount: data.setCount.present ? data.setCount.value : this.setCount,
      codeType: data.codeType.present ? data.codeType.value : this.codeType,
      includePhoto: data.includePhoto.present
          ? data.includePhoto.value
          : this.includePhoto,
      layoutVersion: data.layoutVersion.present
          ? data.layoutVersion.value
          : this.layoutVersion,
      status: data.status.present ? data.status.value : this.status,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Exam(')
          ..write('id: $id, ')
          ..write('code: $code, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('subject: $subject, ')
          ..write('examDate: $examDate, ')
          ..write('questionCount: $questionCount, ')
          ..write('optionCount: $optionCount, ')
          ..write('setCount: $setCount, ')
          ..write('codeType: $codeType, ')
          ..write('includePhoto: $includePhoto, ')
          ..write('layoutVersion: $layoutVersion, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    code,
    name,
    type,
    subject,
    examDate,
    questionCount,
    optionCount,
    setCount,
    codeType,
    includePhoto,
    layoutVersion,
    status,
    createdAt,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Exam &&
          other.id == this.id &&
          other.code == this.code &&
          other.name == this.name &&
          other.type == this.type &&
          other.subject == this.subject &&
          other.examDate == this.examDate &&
          other.questionCount == this.questionCount &&
          other.optionCount == this.optionCount &&
          other.setCount == this.setCount &&
          other.codeType == this.codeType &&
          other.includePhoto == this.includePhoto &&
          other.layoutVersion == this.layoutVersion &&
          other.status == this.status &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt);
}

class ExamsCompanion extends UpdateCompanion<Exam> {
  final Value<int> id;
  final Value<String> code;
  final Value<String> name;
  final Value<String> type;
  final Value<String> subject;
  final Value<DateTime> examDate;
  final Value<int> questionCount;
  final Value<int> optionCount;
  final Value<int> setCount;
  final Value<String> codeType;
  final Value<bool> includePhoto;
  final Value<int> layoutVersion;
  final Value<String> status;
  final Value<DateTime> createdAt;
  final Value<DateTime> updatedAt;
  const ExamsCompanion({
    this.id = const Value.absent(),
    this.code = const Value.absent(),
    this.name = const Value.absent(),
    this.type = const Value.absent(),
    this.subject = const Value.absent(),
    this.examDate = const Value.absent(),
    this.questionCount = const Value.absent(),
    this.optionCount = const Value.absent(),
    this.setCount = const Value.absent(),
    this.codeType = const Value.absent(),
    this.includePhoto = const Value.absent(),
    this.layoutVersion = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  });
  ExamsCompanion.insert({
    this.id = const Value.absent(),
    required String code,
    required String name,
    this.type = const Value.absent(),
    required String subject,
    required DateTime examDate,
    required int questionCount,
    required int optionCount,
    this.setCount = const Value.absent(),
    this.codeType = const Value.absent(),
    this.includePhoto = const Value.absent(),
    this.layoutVersion = const Value.absent(),
    this.status = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
  }) : code = Value(code),
       name = Value(name),
       subject = Value(subject),
       examDate = Value(examDate),
       questionCount = Value(questionCount),
       optionCount = Value(optionCount);
  static Insertable<Exam> custom({
    Expression<int>? id,
    Expression<String>? code,
    Expression<String>? name,
    Expression<String>? type,
    Expression<String>? subject,
    Expression<DateTime>? examDate,
    Expression<int>? questionCount,
    Expression<int>? optionCount,
    Expression<int>? setCount,
    Expression<String>? codeType,
    Expression<bool>? includePhoto,
    Expression<int>? layoutVersion,
    Expression<String>? status,
    Expression<DateTime>? createdAt,
    Expression<DateTime>? updatedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (code != null) 'code': code,
      if (name != null) 'name': name,
      if (type != null) 'type': type,
      if (subject != null) 'subject': subject,
      if (examDate != null) 'exam_date': examDate,
      if (questionCount != null) 'question_count': questionCount,
      if (optionCount != null) 'option_count': optionCount,
      if (setCount != null) 'set_count': setCount,
      if (codeType != null) 'code_type': codeType,
      if (includePhoto != null) 'include_photo': includePhoto,
      if (layoutVersion != null) 'layout_version': layoutVersion,
      if (status != null) 'status': status,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
    });
  }

  ExamsCompanion copyWith({
    Value<int>? id,
    Value<String>? code,
    Value<String>? name,
    Value<String>? type,
    Value<String>? subject,
    Value<DateTime>? examDate,
    Value<int>? questionCount,
    Value<int>? optionCount,
    Value<int>? setCount,
    Value<String>? codeType,
    Value<bool>? includePhoto,
    Value<int>? layoutVersion,
    Value<String>? status,
    Value<DateTime>? createdAt,
    Value<DateTime>? updatedAt,
  }) {
    return ExamsCompanion(
      id: id ?? this.id,
      code: code ?? this.code,
      name: name ?? this.name,
      type: type ?? this.type,
      subject: subject ?? this.subject,
      examDate: examDate ?? this.examDate,
      questionCount: questionCount ?? this.questionCount,
      optionCount: optionCount ?? this.optionCount,
      setCount: setCount ?? this.setCount,
      codeType: codeType ?? this.codeType,
      includePhoto: includePhoto ?? this.includePhoto,
      layoutVersion: layoutVersion ?? this.layoutVersion,
      status: status ?? this.status,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (type.present) {
      map['type'] = Variable<String>(type.value);
    }
    if (subject.present) {
      map['subject'] = Variable<String>(subject.value);
    }
    if (examDate.present) {
      map['exam_date'] = Variable<DateTime>(examDate.value);
    }
    if (questionCount.present) {
      map['question_count'] = Variable<int>(questionCount.value);
    }
    if (optionCount.present) {
      map['option_count'] = Variable<int>(optionCount.value);
    }
    if (setCount.present) {
      map['set_count'] = Variable<int>(setCount.value);
    }
    if (codeType.present) {
      map['code_type'] = Variable<String>(codeType.value);
    }
    if (includePhoto.present) {
      map['include_photo'] = Variable<bool>(includePhoto.value);
    }
    if (layoutVersion.present) {
      map['layout_version'] = Variable<int>(layoutVersion.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExamsCompanion(')
          ..write('id: $id, ')
          ..write('code: $code, ')
          ..write('name: $name, ')
          ..write('type: $type, ')
          ..write('subject: $subject, ')
          ..write('examDate: $examDate, ')
          ..write('questionCount: $questionCount, ')
          ..write('optionCount: $optionCount, ')
          ..write('setCount: $setCount, ')
          ..write('codeType: $codeType, ')
          ..write('includePhoto: $includePhoto, ')
          ..write('layoutVersion: $layoutVersion, ')
          ..write('status: $status, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }
}

class $ExamSectionsTable extends ExamSections
    with TableInfo<$ExamSectionsTable, ExamSection> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExamSectionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _examIdMeta = const VerificationMeta('examId');
  @override
  late final GeneratedColumn<int> examId = GeneratedColumn<int>(
    'exam_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES exams (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _nameMeta = const VerificationMeta('name');
  @override
  late final GeneratedColumn<String> name = GeneratedColumn<String>(
    'name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fromQMeta = const VerificationMeta('fromQ');
  @override
  late final GeneratedColumn<int> fromQ = GeneratedColumn<int>(
    'from_q',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _toQMeta = const VerificationMeta('toQ');
  @override
  late final GeneratedColumn<int> toQ = GeneratedColumn<int>(
    'to_q',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _marksCorrectMeta = const VerificationMeta(
    'marksCorrect',
  );
  @override
  late final GeneratedColumn<int> marksCorrect = GeneratedColumn<int>(
    'marks_correct',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _marksNegativeMeta = const VerificationMeta(
    'marksNegative',
  );
  @override
  late final GeneratedColumn<int> marksNegative = GeneratedColumn<int>(
    'marks_negative',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    examId,
    name,
    fromQ,
    toQ,
    marksCorrect,
    marksNegative,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exam_sections';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExamSection> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('exam_id')) {
      context.handle(
        _examIdMeta,
        examId.isAcceptableOrUnknown(data['exam_id']!, _examIdMeta),
      );
    } else if (isInserting) {
      context.missing(_examIdMeta);
    }
    if (data.containsKey('name')) {
      context.handle(
        _nameMeta,
        name.isAcceptableOrUnknown(data['name']!, _nameMeta),
      );
    } else if (isInserting) {
      context.missing(_nameMeta);
    }
    if (data.containsKey('from_q')) {
      context.handle(
        _fromQMeta,
        fromQ.isAcceptableOrUnknown(data['from_q']!, _fromQMeta),
      );
    } else if (isInserting) {
      context.missing(_fromQMeta);
    }
    if (data.containsKey('to_q')) {
      context.handle(
        _toQMeta,
        toQ.isAcceptableOrUnknown(data['to_q']!, _toQMeta),
      );
    } else if (isInserting) {
      context.missing(_toQMeta);
    }
    if (data.containsKey('marks_correct')) {
      context.handle(
        _marksCorrectMeta,
        marksCorrect.isAcceptableOrUnknown(
          data['marks_correct']!,
          _marksCorrectMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_marksCorrectMeta);
    }
    if (data.containsKey('marks_negative')) {
      context.handle(
        _marksNegativeMeta,
        marksNegative.isAcceptableOrUnknown(
          data['marks_negative']!,
          _marksNegativeMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ExamSection map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExamSection(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      examId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exam_id'],
      )!,
      name: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}name'],
      )!,
      fromQ: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}from_q'],
      )!,
      toQ: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}to_q'],
      )!,
      marksCorrect: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}marks_correct'],
      )!,
      marksNegative: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}marks_negative'],
      )!,
    );
  }

  @override
  $ExamSectionsTable createAlias(String alias) {
    return $ExamSectionsTable(attachedDatabase, alias);
  }
}

class ExamSection extends DataClass implements Insertable<ExamSection> {
  final int id;
  final int examId;
  final String name;
  final int fromQ;
  final int toQ;

  /// Positive marks per correct answer stored in hundredths (100 = 1.00).
  final int marksCorrect;

  /// Negative marks magnitude stored in hundredths (25 = -0.25).
  final int marksNegative;
  const ExamSection({
    required this.id,
    required this.examId,
    required this.name,
    required this.fromQ,
    required this.toQ,
    required this.marksCorrect,
    required this.marksNegative,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['exam_id'] = Variable<int>(examId);
    map['name'] = Variable<String>(name);
    map['from_q'] = Variable<int>(fromQ);
    map['to_q'] = Variable<int>(toQ);
    map['marks_correct'] = Variable<int>(marksCorrect);
    map['marks_negative'] = Variable<int>(marksNegative);
    return map;
  }

  ExamSectionsCompanion toCompanion(bool nullToAbsent) {
    return ExamSectionsCompanion(
      id: Value(id),
      examId: Value(examId),
      name: Value(name),
      fromQ: Value(fromQ),
      toQ: Value(toQ),
      marksCorrect: Value(marksCorrect),
      marksNegative: Value(marksNegative),
    );
  }

  factory ExamSection.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExamSection(
      id: serializer.fromJson<int>(json['id']),
      examId: serializer.fromJson<int>(json['examId']),
      name: serializer.fromJson<String>(json['name']),
      fromQ: serializer.fromJson<int>(json['fromQ']),
      toQ: serializer.fromJson<int>(json['toQ']),
      marksCorrect: serializer.fromJson<int>(json['marksCorrect']),
      marksNegative: serializer.fromJson<int>(json['marksNegative']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'examId': serializer.toJson<int>(examId),
      'name': serializer.toJson<String>(name),
      'fromQ': serializer.toJson<int>(fromQ),
      'toQ': serializer.toJson<int>(toQ),
      'marksCorrect': serializer.toJson<int>(marksCorrect),
      'marksNegative': serializer.toJson<int>(marksNegative),
    };
  }

  ExamSection copyWith({
    int? id,
    int? examId,
    String? name,
    int? fromQ,
    int? toQ,
    int? marksCorrect,
    int? marksNegative,
  }) => ExamSection(
    id: id ?? this.id,
    examId: examId ?? this.examId,
    name: name ?? this.name,
    fromQ: fromQ ?? this.fromQ,
    toQ: toQ ?? this.toQ,
    marksCorrect: marksCorrect ?? this.marksCorrect,
    marksNegative: marksNegative ?? this.marksNegative,
  );
  ExamSection copyWithCompanion(ExamSectionsCompanion data) {
    return ExamSection(
      id: data.id.present ? data.id.value : this.id,
      examId: data.examId.present ? data.examId.value : this.examId,
      name: data.name.present ? data.name.value : this.name,
      fromQ: data.fromQ.present ? data.fromQ.value : this.fromQ,
      toQ: data.toQ.present ? data.toQ.value : this.toQ,
      marksCorrect: data.marksCorrect.present
          ? data.marksCorrect.value
          : this.marksCorrect,
      marksNegative: data.marksNegative.present
          ? data.marksNegative.value
          : this.marksNegative,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExamSection(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('name: $name, ')
          ..write('fromQ: $fromQ, ')
          ..write('toQ: $toQ, ')
          ..write('marksCorrect: $marksCorrect, ')
          ..write('marksNegative: $marksNegative')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, examId, name, fromQ, toQ, marksCorrect, marksNegative);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExamSection &&
          other.id == this.id &&
          other.examId == this.examId &&
          other.name == this.name &&
          other.fromQ == this.fromQ &&
          other.toQ == this.toQ &&
          other.marksCorrect == this.marksCorrect &&
          other.marksNegative == this.marksNegative);
}

class ExamSectionsCompanion extends UpdateCompanion<ExamSection> {
  final Value<int> id;
  final Value<int> examId;
  final Value<String> name;
  final Value<int> fromQ;
  final Value<int> toQ;
  final Value<int> marksCorrect;
  final Value<int> marksNegative;
  const ExamSectionsCompanion({
    this.id = const Value.absent(),
    this.examId = const Value.absent(),
    this.name = const Value.absent(),
    this.fromQ = const Value.absent(),
    this.toQ = const Value.absent(),
    this.marksCorrect = const Value.absent(),
    this.marksNegative = const Value.absent(),
  });
  ExamSectionsCompanion.insert({
    this.id = const Value.absent(),
    required int examId,
    required String name,
    required int fromQ,
    required int toQ,
    required int marksCorrect,
    this.marksNegative = const Value.absent(),
  }) : examId = Value(examId),
       name = Value(name),
       fromQ = Value(fromQ),
       toQ = Value(toQ),
       marksCorrect = Value(marksCorrect);
  static Insertable<ExamSection> custom({
    Expression<int>? id,
    Expression<int>? examId,
    Expression<String>? name,
    Expression<int>? fromQ,
    Expression<int>? toQ,
    Expression<int>? marksCorrect,
    Expression<int>? marksNegative,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (examId != null) 'exam_id': examId,
      if (name != null) 'name': name,
      if (fromQ != null) 'from_q': fromQ,
      if (toQ != null) 'to_q': toQ,
      if (marksCorrect != null) 'marks_correct': marksCorrect,
      if (marksNegative != null) 'marks_negative': marksNegative,
    });
  }

  ExamSectionsCompanion copyWith({
    Value<int>? id,
    Value<int>? examId,
    Value<String>? name,
    Value<int>? fromQ,
    Value<int>? toQ,
    Value<int>? marksCorrect,
    Value<int>? marksNegative,
  }) {
    return ExamSectionsCompanion(
      id: id ?? this.id,
      examId: examId ?? this.examId,
      name: name ?? this.name,
      fromQ: fromQ ?? this.fromQ,
      toQ: toQ ?? this.toQ,
      marksCorrect: marksCorrect ?? this.marksCorrect,
      marksNegative: marksNegative ?? this.marksNegative,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (examId.present) {
      map['exam_id'] = Variable<int>(examId.value);
    }
    if (name.present) {
      map['name'] = Variable<String>(name.value);
    }
    if (fromQ.present) {
      map['from_q'] = Variable<int>(fromQ.value);
    }
    if (toQ.present) {
      map['to_q'] = Variable<int>(toQ.value);
    }
    if (marksCorrect.present) {
      map['marks_correct'] = Variable<int>(marksCorrect.value);
    }
    if (marksNegative.present) {
      map['marks_negative'] = Variable<int>(marksNegative.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExamSectionsCompanion(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('name: $name, ')
          ..write('fromQ: $fromQ, ')
          ..write('toQ: $toQ, ')
          ..write('marksCorrect: $marksCorrect, ')
          ..write('marksNegative: $marksNegative')
          ..write(')'))
        .toString();
  }
}

class $AnswerKeysTable extends AnswerKeys
    with TableInfo<$AnswerKeysTable, AnswerKey> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AnswerKeysTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _examIdMeta = const VerificationMeta('examId');
  @override
  late final GeneratedColumn<int> examId = GeneratedColumn<int>(
    'exam_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES exams (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _setNameMeta = const VerificationMeta(
    'setName',
  );
  @override
  late final GeneratedColumn<String> setName = GeneratedColumn<String>(
    'set_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _questionMeta = const VerificationMeta(
    'question',
  );
  @override
  late final GeneratedColumn<int> question = GeneratedColumn<int>(
    'question',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _correctOptionsMeta = const VerificationMeta(
    'correctOptions',
  );
  @override
  late final GeneratedColumn<String> correctOptions = GeneratedColumn<String>(
    'correct_options',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cancelledMeta = const VerificationMeta(
    'cancelled',
  );
  @override
  late final GeneratedColumn<bool> cancelled = GeneratedColumn<bool>(
    'cancelled',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("cancelled" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    examId,
    setName,
    question,
    correctOptions,
    cancelled,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'answer_keys';
  @override
  VerificationContext validateIntegrity(
    Insertable<AnswerKey> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('exam_id')) {
      context.handle(
        _examIdMeta,
        examId.isAcceptableOrUnknown(data['exam_id']!, _examIdMeta),
      );
    } else if (isInserting) {
      context.missing(_examIdMeta);
    }
    if (data.containsKey('set_name')) {
      context.handle(
        _setNameMeta,
        setName.isAcceptableOrUnknown(data['set_name']!, _setNameMeta),
      );
    } else if (isInserting) {
      context.missing(_setNameMeta);
    }
    if (data.containsKey('question')) {
      context.handle(
        _questionMeta,
        question.isAcceptableOrUnknown(data['question']!, _questionMeta),
      );
    } else if (isInserting) {
      context.missing(_questionMeta);
    }
    if (data.containsKey('correct_options')) {
      context.handle(
        _correctOptionsMeta,
        correctOptions.isAcceptableOrUnknown(
          data['correct_options']!,
          _correctOptionsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_correctOptionsMeta);
    }
    if (data.containsKey('cancelled')) {
      context.handle(
        _cancelledMeta,
        cancelled.isAcceptableOrUnknown(data['cancelled']!, _cancelledMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {examId, setName, question},
  ];
  @override
  AnswerKey map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AnswerKey(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      examId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exam_id'],
      )!,
      setName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}set_name'],
      )!,
      question: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}question'],
      )!,
      correctOptions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}correct_options'],
      )!,
      cancelled: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}cancelled'],
      )!,
    );
  }

  @override
  $AnswerKeysTable createAlias(String alias) {
    return $AnswerKeysTable(attachedDatabase, alias);
  }
}

class AnswerKey extends DataClass implements Insertable<AnswerKey> {
  final int id;
  final int examId;

  /// 'none' when setCount == 0, or 'A'..'D'.
  final String setName;
  final int question;

  /// JSON array of zero-based option indices, e.g. "[0]" or "[1,2]".
  final String correctOptions;
  final bool cancelled;
  const AnswerKey({
    required this.id,
    required this.examId,
    required this.setName,
    required this.question,
    required this.correctOptions,
    required this.cancelled,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['exam_id'] = Variable<int>(examId);
    map['set_name'] = Variable<String>(setName);
    map['question'] = Variable<int>(question);
    map['correct_options'] = Variable<String>(correctOptions);
    map['cancelled'] = Variable<bool>(cancelled);
    return map;
  }

  AnswerKeysCompanion toCompanion(bool nullToAbsent) {
    return AnswerKeysCompanion(
      id: Value(id),
      examId: Value(examId),
      setName: Value(setName),
      question: Value(question),
      correctOptions: Value(correctOptions),
      cancelled: Value(cancelled),
    );
  }

  factory AnswerKey.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AnswerKey(
      id: serializer.fromJson<int>(json['id']),
      examId: serializer.fromJson<int>(json['examId']),
      setName: serializer.fromJson<String>(json['setName']),
      question: serializer.fromJson<int>(json['question']),
      correctOptions: serializer.fromJson<String>(json['correctOptions']),
      cancelled: serializer.fromJson<bool>(json['cancelled']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'examId': serializer.toJson<int>(examId),
      'setName': serializer.toJson<String>(setName),
      'question': serializer.toJson<int>(question),
      'correctOptions': serializer.toJson<String>(correctOptions),
      'cancelled': serializer.toJson<bool>(cancelled),
    };
  }

  AnswerKey copyWith({
    int? id,
    int? examId,
    String? setName,
    int? question,
    String? correctOptions,
    bool? cancelled,
  }) => AnswerKey(
    id: id ?? this.id,
    examId: examId ?? this.examId,
    setName: setName ?? this.setName,
    question: question ?? this.question,
    correctOptions: correctOptions ?? this.correctOptions,
    cancelled: cancelled ?? this.cancelled,
  );
  AnswerKey copyWithCompanion(AnswerKeysCompanion data) {
    return AnswerKey(
      id: data.id.present ? data.id.value : this.id,
      examId: data.examId.present ? data.examId.value : this.examId,
      setName: data.setName.present ? data.setName.value : this.setName,
      question: data.question.present ? data.question.value : this.question,
      correctOptions: data.correctOptions.present
          ? data.correctOptions.value
          : this.correctOptions,
      cancelled: data.cancelled.present ? data.cancelled.value : this.cancelled,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AnswerKey(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('setName: $setName, ')
          ..write('question: $question, ')
          ..write('correctOptions: $correctOptions, ')
          ..write('cancelled: $cancelled')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, examId, setName, question, correctOptions, cancelled);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnswerKey &&
          other.id == this.id &&
          other.examId == this.examId &&
          other.setName == this.setName &&
          other.question == this.question &&
          other.correctOptions == this.correctOptions &&
          other.cancelled == this.cancelled);
}

class AnswerKeysCompanion extends UpdateCompanion<AnswerKey> {
  final Value<int> id;
  final Value<int> examId;
  final Value<String> setName;
  final Value<int> question;
  final Value<String> correctOptions;
  final Value<bool> cancelled;
  const AnswerKeysCompanion({
    this.id = const Value.absent(),
    this.examId = const Value.absent(),
    this.setName = const Value.absent(),
    this.question = const Value.absent(),
    this.correctOptions = const Value.absent(),
    this.cancelled = const Value.absent(),
  });
  AnswerKeysCompanion.insert({
    this.id = const Value.absent(),
    required int examId,
    required String setName,
    required int question,
    required String correctOptions,
    this.cancelled = const Value.absent(),
  }) : examId = Value(examId),
       setName = Value(setName),
       question = Value(question),
       correctOptions = Value(correctOptions);
  static Insertable<AnswerKey> custom({
    Expression<int>? id,
    Expression<int>? examId,
    Expression<String>? setName,
    Expression<int>? question,
    Expression<String>? correctOptions,
    Expression<bool>? cancelled,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (examId != null) 'exam_id': examId,
      if (setName != null) 'set_name': setName,
      if (question != null) 'question': question,
      if (correctOptions != null) 'correct_options': correctOptions,
      if (cancelled != null) 'cancelled': cancelled,
    });
  }

  AnswerKeysCompanion copyWith({
    Value<int>? id,
    Value<int>? examId,
    Value<String>? setName,
    Value<int>? question,
    Value<String>? correctOptions,
    Value<bool>? cancelled,
  }) {
    return AnswerKeysCompanion(
      id: id ?? this.id,
      examId: examId ?? this.examId,
      setName: setName ?? this.setName,
      question: question ?? this.question,
      correctOptions: correctOptions ?? this.correctOptions,
      cancelled: cancelled ?? this.cancelled,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (examId.present) {
      map['exam_id'] = Variable<int>(examId.value);
    }
    if (setName.present) {
      map['set_name'] = Variable<String>(setName.value);
    }
    if (question.present) {
      map['question'] = Variable<int>(question.value);
    }
    if (correctOptions.present) {
      map['correct_options'] = Variable<String>(correctOptions.value);
    }
    if (cancelled.present) {
      map['cancelled'] = Variable<bool>(cancelled.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AnswerKeysCompanion(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('setName: $setName, ')
          ..write('question: $question, ')
          ..write('correctOptions: $correctOptions, ')
          ..write('cancelled: $cancelled')
          ..write(')'))
        .toString();
  }
}

class $ExamStudentsTable extends ExamStudents
    with TableInfo<$ExamStudentsTable, ExamStudent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExamStudentsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _examIdMeta = const VerificationMeta('examId');
  @override
  late final GeneratedColumn<int> examId = GeneratedColumn<int>(
    'exam_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES exams (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _studentIdMeta = const VerificationMeta(
    'studentId',
  );
  @override
  late final GeneratedColumn<int> studentId = GeneratedColumn<int>(
    'student_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES students (id) ON DELETE SET NULL',
    ),
  );
  static const VerificationMeta _codeMeta = const VerificationMeta('code');
  @override
  late final GeneratedColumn<String> code = GeneratedColumn<String>(
    'code',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _isSpareMeta = const VerificationMeta(
    'isSpare',
  );
  @override
  late final GeneratedColumn<bool> isSpare = GeneratedColumn<bool>(
    'is_spare',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_spare" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _snapshotPinMeta = const VerificationMeta(
    'snapshotPin',
  );
  @override
  late final GeneratedColumn<String> snapshotPin = GeneratedColumn<String>(
    'snapshot_pin',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _snapshotNameMeta = const VerificationMeta(
    'snapshotName',
  );
  @override
  late final GeneratedColumn<String> snapshotName = GeneratedColumn<String>(
    'snapshot_name',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _snapshotYearMeta = const VerificationMeta(
    'snapshotYear',
  );
  @override
  late final GeneratedColumn<String> snapshotYear = GeneratedColumn<String>(
    'snapshot_year',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _snapshotBranchMeta = const VerificationMeta(
    'snapshotBranch',
  );
  @override
  late final GeneratedColumn<String> snapshotBranch = GeneratedColumn<String>(
    'snapshot_branch',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _snapshotSectionMeta = const VerificationMeta(
    'snapshotSection',
  );
  @override
  late final GeneratedColumn<String> snapshotSection = GeneratedColumn<String>(
    'snapshot_section',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _snapshotRoomMeta = const VerificationMeta(
    'snapshotRoom',
  );
  @override
  late final GeneratedColumn<String> snapshotRoom = GeneratedColumn<String>(
    'snapshot_room',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _snapshotParentPhoneMeta =
      const VerificationMeta('snapshotParentPhone');
  @override
  late final GeneratedColumn<String> snapshotParentPhone =
      GeneratedColumn<String>(
        'snapshot_parent_phone',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant(''),
      );
  static const VerificationMeta _snapshotConsentMeta = const VerificationMeta(
    'snapshotConsent',
  );
  @override
  late final GeneratedColumn<bool> snapshotConsent = GeneratedColumn<bool>(
    'snapshot_consent',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("snapshot_consent" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _snapshotPhotoPathMeta = const VerificationMeta(
    'snapshotPhotoPath',
  );
  @override
  late final GeneratedColumn<String> snapshotPhotoPath =
      GeneratedColumn<String>(
        'snapshot_photo_path',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    examId,
    studentId,
    code,
    isSpare,
    snapshotPin,
    snapshotName,
    snapshotYear,
    snapshotBranch,
    snapshotSection,
    snapshotRoom,
    snapshotParentPhone,
    snapshotConsent,
    snapshotPhotoPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exam_students';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExamStudent> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('exam_id')) {
      context.handle(
        _examIdMeta,
        examId.isAcceptableOrUnknown(data['exam_id']!, _examIdMeta),
      );
    } else if (isInserting) {
      context.missing(_examIdMeta);
    }
    if (data.containsKey('student_id')) {
      context.handle(
        _studentIdMeta,
        studentId.isAcceptableOrUnknown(data['student_id']!, _studentIdMeta),
      );
    }
    if (data.containsKey('code')) {
      context.handle(
        _codeMeta,
        code.isAcceptableOrUnknown(data['code']!, _codeMeta),
      );
    } else if (isInserting) {
      context.missing(_codeMeta);
    }
    if (data.containsKey('is_spare')) {
      context.handle(
        _isSpareMeta,
        isSpare.isAcceptableOrUnknown(data['is_spare']!, _isSpareMeta),
      );
    }
    if (data.containsKey('snapshot_pin')) {
      context.handle(
        _snapshotPinMeta,
        snapshotPin.isAcceptableOrUnknown(
          data['snapshot_pin']!,
          _snapshotPinMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_name')) {
      context.handle(
        _snapshotNameMeta,
        snapshotName.isAcceptableOrUnknown(
          data['snapshot_name']!,
          _snapshotNameMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_year')) {
      context.handle(
        _snapshotYearMeta,
        snapshotYear.isAcceptableOrUnknown(
          data['snapshot_year']!,
          _snapshotYearMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_branch')) {
      context.handle(
        _snapshotBranchMeta,
        snapshotBranch.isAcceptableOrUnknown(
          data['snapshot_branch']!,
          _snapshotBranchMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_section')) {
      context.handle(
        _snapshotSectionMeta,
        snapshotSection.isAcceptableOrUnknown(
          data['snapshot_section']!,
          _snapshotSectionMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_room')) {
      context.handle(
        _snapshotRoomMeta,
        snapshotRoom.isAcceptableOrUnknown(
          data['snapshot_room']!,
          _snapshotRoomMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_parent_phone')) {
      context.handle(
        _snapshotParentPhoneMeta,
        snapshotParentPhone.isAcceptableOrUnknown(
          data['snapshot_parent_phone']!,
          _snapshotParentPhoneMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_consent')) {
      context.handle(
        _snapshotConsentMeta,
        snapshotConsent.isAcceptableOrUnknown(
          data['snapshot_consent']!,
          _snapshotConsentMeta,
        ),
      );
    }
    if (data.containsKey('snapshot_photo_path')) {
      context.handle(
        _snapshotPhotoPathMeta,
        snapshotPhotoPath.isAcceptableOrUnknown(
          data['snapshot_photo_path']!,
          _snapshotPhotoPathMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {examId, code},
  ];
  @override
  ExamStudent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExamStudent(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      examId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exam_id'],
      )!,
      studentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}student_id'],
      ),
      code: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}code'],
      )!,
      isSpare: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_spare'],
      )!,
      snapshotPin: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_pin'],
      )!,
      snapshotName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_name'],
      )!,
      snapshotYear: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_year'],
      )!,
      snapshotBranch: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_branch'],
      )!,
      snapshotSection: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_section'],
      )!,
      snapshotRoom: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_room'],
      )!,
      snapshotParentPhone: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_parent_phone'],
      )!,
      snapshotConsent: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}snapshot_consent'],
      )!,
      snapshotPhotoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}snapshot_photo_path'],
      ),
    );
  }

  @override
  $ExamStudentsTable createAlias(String alias) {
    return $ExamStudentsTable(attachedDatabase, alias);
  }
}

class ExamStudent extends DataClass implements Insertable<ExamStudent> {
  final int id;
  final int examId;
  final int? studentId;
  final String code;
  final bool isSpare;
  final String snapshotPin;
  final String snapshotName;
  final String snapshotYear;
  final String snapshotBranch;
  final String snapshotSection;
  final String snapshotRoom;
  final String snapshotParentPhone;
  final bool snapshotConsent;
  final String? snapshotPhotoPath;
  const ExamStudent({
    required this.id,
    required this.examId,
    this.studentId,
    required this.code,
    required this.isSpare,
    required this.snapshotPin,
    required this.snapshotName,
    required this.snapshotYear,
    required this.snapshotBranch,
    required this.snapshotSection,
    required this.snapshotRoom,
    required this.snapshotParentPhone,
    required this.snapshotConsent,
    this.snapshotPhotoPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['exam_id'] = Variable<int>(examId);
    if (!nullToAbsent || studentId != null) {
      map['student_id'] = Variable<int>(studentId);
    }
    map['code'] = Variable<String>(code);
    map['is_spare'] = Variable<bool>(isSpare);
    map['snapshot_pin'] = Variable<String>(snapshotPin);
    map['snapshot_name'] = Variable<String>(snapshotName);
    map['snapshot_year'] = Variable<String>(snapshotYear);
    map['snapshot_branch'] = Variable<String>(snapshotBranch);
    map['snapshot_section'] = Variable<String>(snapshotSection);
    map['snapshot_room'] = Variable<String>(snapshotRoom);
    map['snapshot_parent_phone'] = Variable<String>(snapshotParentPhone);
    map['snapshot_consent'] = Variable<bool>(snapshotConsent);
    if (!nullToAbsent || snapshotPhotoPath != null) {
      map['snapshot_photo_path'] = Variable<String>(snapshotPhotoPath);
    }
    return map;
  }

  ExamStudentsCompanion toCompanion(bool nullToAbsent) {
    return ExamStudentsCompanion(
      id: Value(id),
      examId: Value(examId),
      studentId: studentId == null && nullToAbsent
          ? const Value.absent()
          : Value(studentId),
      code: Value(code),
      isSpare: Value(isSpare),
      snapshotPin: Value(snapshotPin),
      snapshotName: Value(snapshotName),
      snapshotYear: Value(snapshotYear),
      snapshotBranch: Value(snapshotBranch),
      snapshotSection: Value(snapshotSection),
      snapshotRoom: Value(snapshotRoom),
      snapshotParentPhone: Value(snapshotParentPhone),
      snapshotConsent: Value(snapshotConsent),
      snapshotPhotoPath: snapshotPhotoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(snapshotPhotoPath),
    );
  }

  factory ExamStudent.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExamStudent(
      id: serializer.fromJson<int>(json['id']),
      examId: serializer.fromJson<int>(json['examId']),
      studentId: serializer.fromJson<int?>(json['studentId']),
      code: serializer.fromJson<String>(json['code']),
      isSpare: serializer.fromJson<bool>(json['isSpare']),
      snapshotPin: serializer.fromJson<String>(json['snapshotPin']),
      snapshotName: serializer.fromJson<String>(json['snapshotName']),
      snapshotYear: serializer.fromJson<String>(json['snapshotYear']),
      snapshotBranch: serializer.fromJson<String>(json['snapshotBranch']),
      snapshotSection: serializer.fromJson<String>(json['snapshotSection']),
      snapshotRoom: serializer.fromJson<String>(json['snapshotRoom']),
      snapshotParentPhone: serializer.fromJson<String>(
        json['snapshotParentPhone'],
      ),
      snapshotConsent: serializer.fromJson<bool>(json['snapshotConsent']),
      snapshotPhotoPath: serializer.fromJson<String?>(
        json['snapshotPhotoPath'],
      ),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'examId': serializer.toJson<int>(examId),
      'studentId': serializer.toJson<int?>(studentId),
      'code': serializer.toJson<String>(code),
      'isSpare': serializer.toJson<bool>(isSpare),
      'snapshotPin': serializer.toJson<String>(snapshotPin),
      'snapshotName': serializer.toJson<String>(snapshotName),
      'snapshotYear': serializer.toJson<String>(snapshotYear),
      'snapshotBranch': serializer.toJson<String>(snapshotBranch),
      'snapshotSection': serializer.toJson<String>(snapshotSection),
      'snapshotRoom': serializer.toJson<String>(snapshotRoom),
      'snapshotParentPhone': serializer.toJson<String>(snapshotParentPhone),
      'snapshotConsent': serializer.toJson<bool>(snapshotConsent),
      'snapshotPhotoPath': serializer.toJson<String?>(snapshotPhotoPath),
    };
  }

  ExamStudent copyWith({
    int? id,
    int? examId,
    Value<int?> studentId = const Value.absent(),
    String? code,
    bool? isSpare,
    String? snapshotPin,
    String? snapshotName,
    String? snapshotYear,
    String? snapshotBranch,
    String? snapshotSection,
    String? snapshotRoom,
    String? snapshotParentPhone,
    bool? snapshotConsent,
    Value<String?> snapshotPhotoPath = const Value.absent(),
  }) => ExamStudent(
    id: id ?? this.id,
    examId: examId ?? this.examId,
    studentId: studentId.present ? studentId.value : this.studentId,
    code: code ?? this.code,
    isSpare: isSpare ?? this.isSpare,
    snapshotPin: snapshotPin ?? this.snapshotPin,
    snapshotName: snapshotName ?? this.snapshotName,
    snapshotYear: snapshotYear ?? this.snapshotYear,
    snapshotBranch: snapshotBranch ?? this.snapshotBranch,
    snapshotSection: snapshotSection ?? this.snapshotSection,
    snapshotRoom: snapshotRoom ?? this.snapshotRoom,
    snapshotParentPhone: snapshotParentPhone ?? this.snapshotParentPhone,
    snapshotConsent: snapshotConsent ?? this.snapshotConsent,
    snapshotPhotoPath: snapshotPhotoPath.present
        ? snapshotPhotoPath.value
        : this.snapshotPhotoPath,
  );
  ExamStudent copyWithCompanion(ExamStudentsCompanion data) {
    return ExamStudent(
      id: data.id.present ? data.id.value : this.id,
      examId: data.examId.present ? data.examId.value : this.examId,
      studentId: data.studentId.present ? data.studentId.value : this.studentId,
      code: data.code.present ? data.code.value : this.code,
      isSpare: data.isSpare.present ? data.isSpare.value : this.isSpare,
      snapshotPin: data.snapshotPin.present
          ? data.snapshotPin.value
          : this.snapshotPin,
      snapshotName: data.snapshotName.present
          ? data.snapshotName.value
          : this.snapshotName,
      snapshotYear: data.snapshotYear.present
          ? data.snapshotYear.value
          : this.snapshotYear,
      snapshotBranch: data.snapshotBranch.present
          ? data.snapshotBranch.value
          : this.snapshotBranch,
      snapshotSection: data.snapshotSection.present
          ? data.snapshotSection.value
          : this.snapshotSection,
      snapshotRoom: data.snapshotRoom.present
          ? data.snapshotRoom.value
          : this.snapshotRoom,
      snapshotParentPhone: data.snapshotParentPhone.present
          ? data.snapshotParentPhone.value
          : this.snapshotParentPhone,
      snapshotConsent: data.snapshotConsent.present
          ? data.snapshotConsent.value
          : this.snapshotConsent,
      snapshotPhotoPath: data.snapshotPhotoPath.present
          ? data.snapshotPhotoPath.value
          : this.snapshotPhotoPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExamStudent(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('studentId: $studentId, ')
          ..write('code: $code, ')
          ..write('isSpare: $isSpare, ')
          ..write('snapshotPin: $snapshotPin, ')
          ..write('snapshotName: $snapshotName, ')
          ..write('snapshotYear: $snapshotYear, ')
          ..write('snapshotBranch: $snapshotBranch, ')
          ..write('snapshotSection: $snapshotSection, ')
          ..write('snapshotRoom: $snapshotRoom, ')
          ..write('snapshotParentPhone: $snapshotParentPhone, ')
          ..write('snapshotConsent: $snapshotConsent, ')
          ..write('snapshotPhotoPath: $snapshotPhotoPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    examId,
    studentId,
    code,
    isSpare,
    snapshotPin,
    snapshotName,
    snapshotYear,
    snapshotBranch,
    snapshotSection,
    snapshotRoom,
    snapshotParentPhone,
    snapshotConsent,
    snapshotPhotoPath,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExamStudent &&
          other.id == this.id &&
          other.examId == this.examId &&
          other.studentId == this.studentId &&
          other.code == this.code &&
          other.isSpare == this.isSpare &&
          other.snapshotPin == this.snapshotPin &&
          other.snapshotName == this.snapshotName &&
          other.snapshotYear == this.snapshotYear &&
          other.snapshotBranch == this.snapshotBranch &&
          other.snapshotSection == this.snapshotSection &&
          other.snapshotRoom == this.snapshotRoom &&
          other.snapshotParentPhone == this.snapshotParentPhone &&
          other.snapshotConsent == this.snapshotConsent &&
          other.snapshotPhotoPath == this.snapshotPhotoPath);
}

class ExamStudentsCompanion extends UpdateCompanion<ExamStudent> {
  final Value<int> id;
  final Value<int> examId;
  final Value<int?> studentId;
  final Value<String> code;
  final Value<bool> isSpare;
  final Value<String> snapshotPin;
  final Value<String> snapshotName;
  final Value<String> snapshotYear;
  final Value<String> snapshotBranch;
  final Value<String> snapshotSection;
  final Value<String> snapshotRoom;
  final Value<String> snapshotParentPhone;
  final Value<bool> snapshotConsent;
  final Value<String?> snapshotPhotoPath;
  const ExamStudentsCompanion({
    this.id = const Value.absent(),
    this.examId = const Value.absent(),
    this.studentId = const Value.absent(),
    this.code = const Value.absent(),
    this.isSpare = const Value.absent(),
    this.snapshotPin = const Value.absent(),
    this.snapshotName = const Value.absent(),
    this.snapshotYear = const Value.absent(),
    this.snapshotBranch = const Value.absent(),
    this.snapshotSection = const Value.absent(),
    this.snapshotRoom = const Value.absent(),
    this.snapshotParentPhone = const Value.absent(),
    this.snapshotConsent = const Value.absent(),
    this.snapshotPhotoPath = const Value.absent(),
  });
  ExamStudentsCompanion.insert({
    this.id = const Value.absent(),
    required int examId,
    this.studentId = const Value.absent(),
    required String code,
    this.isSpare = const Value.absent(),
    this.snapshotPin = const Value.absent(),
    this.snapshotName = const Value.absent(),
    this.snapshotYear = const Value.absent(),
    this.snapshotBranch = const Value.absent(),
    this.snapshotSection = const Value.absent(),
    this.snapshotRoom = const Value.absent(),
    this.snapshotParentPhone = const Value.absent(),
    this.snapshotConsent = const Value.absent(),
    this.snapshotPhotoPath = const Value.absent(),
  }) : examId = Value(examId),
       code = Value(code);
  static Insertable<ExamStudent> custom({
    Expression<int>? id,
    Expression<int>? examId,
    Expression<int>? studentId,
    Expression<String>? code,
    Expression<bool>? isSpare,
    Expression<String>? snapshotPin,
    Expression<String>? snapshotName,
    Expression<String>? snapshotYear,
    Expression<String>? snapshotBranch,
    Expression<String>? snapshotSection,
    Expression<String>? snapshotRoom,
    Expression<String>? snapshotParentPhone,
    Expression<bool>? snapshotConsent,
    Expression<String>? snapshotPhotoPath,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (examId != null) 'exam_id': examId,
      if (studentId != null) 'student_id': studentId,
      if (code != null) 'code': code,
      if (isSpare != null) 'is_spare': isSpare,
      if (snapshotPin != null) 'snapshot_pin': snapshotPin,
      if (snapshotName != null) 'snapshot_name': snapshotName,
      if (snapshotYear != null) 'snapshot_year': snapshotYear,
      if (snapshotBranch != null) 'snapshot_branch': snapshotBranch,
      if (snapshotSection != null) 'snapshot_section': snapshotSection,
      if (snapshotRoom != null) 'snapshot_room': snapshotRoom,
      if (snapshotParentPhone != null)
        'snapshot_parent_phone': snapshotParentPhone,
      if (snapshotConsent != null) 'snapshot_consent': snapshotConsent,
      if (snapshotPhotoPath != null) 'snapshot_photo_path': snapshotPhotoPath,
    });
  }

  ExamStudentsCompanion copyWith({
    Value<int>? id,
    Value<int>? examId,
    Value<int?>? studentId,
    Value<String>? code,
    Value<bool>? isSpare,
    Value<String>? snapshotPin,
    Value<String>? snapshotName,
    Value<String>? snapshotYear,
    Value<String>? snapshotBranch,
    Value<String>? snapshotSection,
    Value<String>? snapshotRoom,
    Value<String>? snapshotParentPhone,
    Value<bool>? snapshotConsent,
    Value<String?>? snapshotPhotoPath,
  }) {
    return ExamStudentsCompanion(
      id: id ?? this.id,
      examId: examId ?? this.examId,
      studentId: studentId ?? this.studentId,
      code: code ?? this.code,
      isSpare: isSpare ?? this.isSpare,
      snapshotPin: snapshotPin ?? this.snapshotPin,
      snapshotName: snapshotName ?? this.snapshotName,
      snapshotYear: snapshotYear ?? this.snapshotYear,
      snapshotBranch: snapshotBranch ?? this.snapshotBranch,
      snapshotSection: snapshotSection ?? this.snapshotSection,
      snapshotRoom: snapshotRoom ?? this.snapshotRoom,
      snapshotParentPhone: snapshotParentPhone ?? this.snapshotParentPhone,
      snapshotConsent: snapshotConsent ?? this.snapshotConsent,
      snapshotPhotoPath: snapshotPhotoPath ?? this.snapshotPhotoPath,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (examId.present) {
      map['exam_id'] = Variable<int>(examId.value);
    }
    if (studentId.present) {
      map['student_id'] = Variable<int>(studentId.value);
    }
    if (code.present) {
      map['code'] = Variable<String>(code.value);
    }
    if (isSpare.present) {
      map['is_spare'] = Variable<bool>(isSpare.value);
    }
    if (snapshotPin.present) {
      map['snapshot_pin'] = Variable<String>(snapshotPin.value);
    }
    if (snapshotName.present) {
      map['snapshot_name'] = Variable<String>(snapshotName.value);
    }
    if (snapshotYear.present) {
      map['snapshot_year'] = Variable<String>(snapshotYear.value);
    }
    if (snapshotBranch.present) {
      map['snapshot_branch'] = Variable<String>(snapshotBranch.value);
    }
    if (snapshotSection.present) {
      map['snapshot_section'] = Variable<String>(snapshotSection.value);
    }
    if (snapshotRoom.present) {
      map['snapshot_room'] = Variable<String>(snapshotRoom.value);
    }
    if (snapshotParentPhone.present) {
      map['snapshot_parent_phone'] = Variable<String>(
        snapshotParentPhone.value,
      );
    }
    if (snapshotConsent.present) {
      map['snapshot_consent'] = Variable<bool>(snapshotConsent.value);
    }
    if (snapshotPhotoPath.present) {
      map['snapshot_photo_path'] = Variable<String>(snapshotPhotoPath.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExamStudentsCompanion(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('studentId: $studentId, ')
          ..write('code: $code, ')
          ..write('isSpare: $isSpare, ')
          ..write('snapshotPin: $snapshotPin, ')
          ..write('snapshotName: $snapshotName, ')
          ..write('snapshotYear: $snapshotYear, ')
          ..write('snapshotBranch: $snapshotBranch, ')
          ..write('snapshotSection: $snapshotSection, ')
          ..write('snapshotRoom: $snapshotRoom, ')
          ..write('snapshotParentPhone: $snapshotParentPhone, ')
          ..write('snapshotConsent: $snapshotConsent, ')
          ..write('snapshotPhotoPath: $snapshotPhotoPath')
          ..write(')'))
        .toString();
  }
}

class $ScansTable extends Scans with TableInfo<$ScansTable, Scan> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ScansTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _examIdMeta = const VerificationMeta('examId');
  @override
  late final GeneratedColumn<int> examId = GeneratedColumn<int>(
    'exam_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES exams (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _examStudentIdMeta = const VerificationMeta(
    'examStudentId',
  );
  @override
  late final GeneratedColumn<int> examStudentId = GeneratedColumn<int>(
    'exam_student_id',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES exam_students (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _pageMeta = const VerificationMeta('page');
  @override
  late final GeneratedColumn<int> page = GeneratedColumn<int>(
    'page',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _setLabelMeta = const VerificationMeta(
    'setLabel',
  );
  @override
  late final GeneratedColumn<String> setLabel = GeneratedColumn<String>(
    'set_label',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _imagePathMeta = const VerificationMeta(
    'imagePath',
  );
  @override
  late final GeneratedColumn<String> imagePath = GeneratedColumn<String>(
    'image_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _originalImagePathMeta = const VerificationMeta(
    'originalImagePath',
  );
  @override
  late final GeneratedColumn<String> originalImagePath =
      GeneratedColumn<String>(
        'original_image_path',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _sheetQualityMeta = const VerificationMeta(
    'sheetQuality',
  );
  @override
  late final GeneratedColumn<double> sheetQuality = GeneratedColumn<double>(
    'sheet_quality',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _scannedAtMeta = const VerificationMeta(
    'scannedAt',
  );
  @override
  late final GeneratedColumn<DateTime> scannedAt = GeneratedColumn<DateTime>(
    'scanned_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    examId,
    examStudentId,
    page,
    setLabel,
    imagePath,
    originalImagePath,
    sheetQuality,
    status,
    scannedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'scans';
  @override
  VerificationContext validateIntegrity(
    Insertable<Scan> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('exam_id')) {
      context.handle(
        _examIdMeta,
        examId.isAcceptableOrUnknown(data['exam_id']!, _examIdMeta),
      );
    } else if (isInserting) {
      context.missing(_examIdMeta);
    }
    if (data.containsKey('exam_student_id')) {
      context.handle(
        _examStudentIdMeta,
        examStudentId.isAcceptableOrUnknown(
          data['exam_student_id']!,
          _examStudentIdMeta,
        ),
      );
    }
    if (data.containsKey('page')) {
      context.handle(
        _pageMeta,
        page.isAcceptableOrUnknown(data['page']!, _pageMeta),
      );
    } else if (isInserting) {
      context.missing(_pageMeta);
    }
    if (data.containsKey('set_label')) {
      context.handle(
        _setLabelMeta,
        setLabel.isAcceptableOrUnknown(data['set_label']!, _setLabelMeta),
      );
    }
    if (data.containsKey('image_path')) {
      context.handle(
        _imagePathMeta,
        imagePath.isAcceptableOrUnknown(data['image_path']!, _imagePathMeta),
      );
    } else if (isInserting) {
      context.missing(_imagePathMeta);
    }
    if (data.containsKey('original_image_path')) {
      context.handle(
        _originalImagePathMeta,
        originalImagePath.isAcceptableOrUnknown(
          data['original_image_path']!,
          _originalImagePathMeta,
        ),
      );
    }
    if (data.containsKey('sheet_quality')) {
      context.handle(
        _sheetQualityMeta,
        sheetQuality.isAcceptableOrUnknown(
          data['sheet_quality']!,
          _sheetQualityMeta,
        ),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    } else if (isInserting) {
      context.missing(_statusMeta);
    }
    if (data.containsKey('scanned_at')) {
      context.handle(
        _scannedAtMeta,
        scannedAt.isAcceptableOrUnknown(data['scanned_at']!, _scannedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Scan map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Scan(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      examId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exam_id'],
      )!,
      examStudentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exam_student_id'],
      ),
      page: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}page'],
      )!,
      setLabel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}set_label'],
      ),
      imagePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}image_path'],
      )!,
      originalImagePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}original_image_path'],
      ),
      sheetQuality: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}sheet_quality'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      scannedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}scanned_at'],
      )!,
    );
  }

  @override
  $ScansTable createAlias(String alias) {
    return $ScansTable(attachedDatabase, alias);
  }
}

class Scan extends DataClass implements Insertable<Scan> {
  final int id;
  final int examId;
  final int? examStudentId;
  final int page;
  final String? setLabel;

  /// Path to the aligned/warped sheet PNG (stored in app-private storage).
  final String imagePath;

  /// Optional path to the original captured photo before warping.
  final String? originalImagePath;

  /// Per-sheet 2-means separation (`mu1 - mu0`).
  final double sheetQuality;

  /// 'ok' | 'flagged' | 'incomplete'
  final String status;
  final DateTime scannedAt;
  const Scan({
    required this.id,
    required this.examId,
    this.examStudentId,
    required this.page,
    this.setLabel,
    required this.imagePath,
    this.originalImagePath,
    required this.sheetQuality,
    required this.status,
    required this.scannedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['exam_id'] = Variable<int>(examId);
    if (!nullToAbsent || examStudentId != null) {
      map['exam_student_id'] = Variable<int>(examStudentId);
    }
    map['page'] = Variable<int>(page);
    if (!nullToAbsent || setLabel != null) {
      map['set_label'] = Variable<String>(setLabel);
    }
    map['image_path'] = Variable<String>(imagePath);
    if (!nullToAbsent || originalImagePath != null) {
      map['original_image_path'] = Variable<String>(originalImagePath);
    }
    map['sheet_quality'] = Variable<double>(sheetQuality);
    map['status'] = Variable<String>(status);
    map['scanned_at'] = Variable<DateTime>(scannedAt);
    return map;
  }

  ScansCompanion toCompanion(bool nullToAbsent) {
    return ScansCompanion(
      id: Value(id),
      examId: Value(examId),
      examStudentId: examStudentId == null && nullToAbsent
          ? const Value.absent()
          : Value(examStudentId),
      page: Value(page),
      setLabel: setLabel == null && nullToAbsent
          ? const Value.absent()
          : Value(setLabel),
      imagePath: Value(imagePath),
      originalImagePath: originalImagePath == null && nullToAbsent
          ? const Value.absent()
          : Value(originalImagePath),
      sheetQuality: Value(sheetQuality),
      status: Value(status),
      scannedAt: Value(scannedAt),
    );
  }

  factory Scan.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Scan(
      id: serializer.fromJson<int>(json['id']),
      examId: serializer.fromJson<int>(json['examId']),
      examStudentId: serializer.fromJson<int?>(json['examStudentId']),
      page: serializer.fromJson<int>(json['page']),
      setLabel: serializer.fromJson<String?>(json['setLabel']),
      imagePath: serializer.fromJson<String>(json['imagePath']),
      originalImagePath: serializer.fromJson<String?>(
        json['originalImagePath'],
      ),
      sheetQuality: serializer.fromJson<double>(json['sheetQuality']),
      status: serializer.fromJson<String>(json['status']),
      scannedAt: serializer.fromJson<DateTime>(json['scannedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'examId': serializer.toJson<int>(examId),
      'examStudentId': serializer.toJson<int?>(examStudentId),
      'page': serializer.toJson<int>(page),
      'setLabel': serializer.toJson<String?>(setLabel),
      'imagePath': serializer.toJson<String>(imagePath),
      'originalImagePath': serializer.toJson<String?>(originalImagePath),
      'sheetQuality': serializer.toJson<double>(sheetQuality),
      'status': serializer.toJson<String>(status),
      'scannedAt': serializer.toJson<DateTime>(scannedAt),
    };
  }

  Scan copyWith({
    int? id,
    int? examId,
    Value<int?> examStudentId = const Value.absent(),
    int? page,
    Value<String?> setLabel = const Value.absent(),
    String? imagePath,
    Value<String?> originalImagePath = const Value.absent(),
    double? sheetQuality,
    String? status,
    DateTime? scannedAt,
  }) => Scan(
    id: id ?? this.id,
    examId: examId ?? this.examId,
    examStudentId: examStudentId.present
        ? examStudentId.value
        : this.examStudentId,
    page: page ?? this.page,
    setLabel: setLabel.present ? setLabel.value : this.setLabel,
    imagePath: imagePath ?? this.imagePath,
    originalImagePath: originalImagePath.present
        ? originalImagePath.value
        : this.originalImagePath,
    sheetQuality: sheetQuality ?? this.sheetQuality,
    status: status ?? this.status,
    scannedAt: scannedAt ?? this.scannedAt,
  );
  Scan copyWithCompanion(ScansCompanion data) {
    return Scan(
      id: data.id.present ? data.id.value : this.id,
      examId: data.examId.present ? data.examId.value : this.examId,
      examStudentId: data.examStudentId.present
          ? data.examStudentId.value
          : this.examStudentId,
      page: data.page.present ? data.page.value : this.page,
      setLabel: data.setLabel.present ? data.setLabel.value : this.setLabel,
      imagePath: data.imagePath.present ? data.imagePath.value : this.imagePath,
      originalImagePath: data.originalImagePath.present
          ? data.originalImagePath.value
          : this.originalImagePath,
      sheetQuality: data.sheetQuality.present
          ? data.sheetQuality.value
          : this.sheetQuality,
      status: data.status.present ? data.status.value : this.status,
      scannedAt: data.scannedAt.present ? data.scannedAt.value : this.scannedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Scan(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('examStudentId: $examStudentId, ')
          ..write('page: $page, ')
          ..write('setLabel: $setLabel, ')
          ..write('imagePath: $imagePath, ')
          ..write('originalImagePath: $originalImagePath, ')
          ..write('sheetQuality: $sheetQuality, ')
          ..write('status: $status, ')
          ..write('scannedAt: $scannedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    examId,
    examStudentId,
    page,
    setLabel,
    imagePath,
    originalImagePath,
    sheetQuality,
    status,
    scannedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Scan &&
          other.id == this.id &&
          other.examId == this.examId &&
          other.examStudentId == this.examStudentId &&
          other.page == this.page &&
          other.setLabel == this.setLabel &&
          other.imagePath == this.imagePath &&
          other.originalImagePath == this.originalImagePath &&
          other.sheetQuality == this.sheetQuality &&
          other.status == this.status &&
          other.scannedAt == this.scannedAt);
}

class ScansCompanion extends UpdateCompanion<Scan> {
  final Value<int> id;
  final Value<int> examId;
  final Value<int?> examStudentId;
  final Value<int> page;
  final Value<String?> setLabel;
  final Value<String> imagePath;
  final Value<String?> originalImagePath;
  final Value<double> sheetQuality;
  final Value<String> status;
  final Value<DateTime> scannedAt;
  const ScansCompanion({
    this.id = const Value.absent(),
    this.examId = const Value.absent(),
    this.examStudentId = const Value.absent(),
    this.page = const Value.absent(),
    this.setLabel = const Value.absent(),
    this.imagePath = const Value.absent(),
    this.originalImagePath = const Value.absent(),
    this.sheetQuality = const Value.absent(),
    this.status = const Value.absent(),
    this.scannedAt = const Value.absent(),
  });
  ScansCompanion.insert({
    this.id = const Value.absent(),
    required int examId,
    this.examStudentId = const Value.absent(),
    required int page,
    this.setLabel = const Value.absent(),
    required String imagePath,
    this.originalImagePath = const Value.absent(),
    this.sheetQuality = const Value.absent(),
    required String status,
    this.scannedAt = const Value.absent(),
  }) : examId = Value(examId),
       page = Value(page),
       imagePath = Value(imagePath),
       status = Value(status);
  static Insertable<Scan> custom({
    Expression<int>? id,
    Expression<int>? examId,
    Expression<int>? examStudentId,
    Expression<int>? page,
    Expression<String>? setLabel,
    Expression<String>? imagePath,
    Expression<String>? originalImagePath,
    Expression<double>? sheetQuality,
    Expression<String>? status,
    Expression<DateTime>? scannedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (examId != null) 'exam_id': examId,
      if (examStudentId != null) 'exam_student_id': examStudentId,
      if (page != null) 'page': page,
      if (setLabel != null) 'set_label': setLabel,
      if (imagePath != null) 'image_path': imagePath,
      if (originalImagePath != null) 'original_image_path': originalImagePath,
      if (sheetQuality != null) 'sheet_quality': sheetQuality,
      if (status != null) 'status': status,
      if (scannedAt != null) 'scanned_at': scannedAt,
    });
  }

  ScansCompanion copyWith({
    Value<int>? id,
    Value<int>? examId,
    Value<int?>? examStudentId,
    Value<int>? page,
    Value<String?>? setLabel,
    Value<String>? imagePath,
    Value<String?>? originalImagePath,
    Value<double>? sheetQuality,
    Value<String>? status,
    Value<DateTime>? scannedAt,
  }) {
    return ScansCompanion(
      id: id ?? this.id,
      examId: examId ?? this.examId,
      examStudentId: examStudentId ?? this.examStudentId,
      page: page ?? this.page,
      setLabel: setLabel ?? this.setLabel,
      imagePath: imagePath ?? this.imagePath,
      originalImagePath: originalImagePath ?? this.originalImagePath,
      sheetQuality: sheetQuality ?? this.sheetQuality,
      status: status ?? this.status,
      scannedAt: scannedAt ?? this.scannedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (examId.present) {
      map['exam_id'] = Variable<int>(examId.value);
    }
    if (examStudentId.present) {
      map['exam_student_id'] = Variable<int>(examStudentId.value);
    }
    if (page.present) {
      map['page'] = Variable<int>(page.value);
    }
    if (setLabel.present) {
      map['set_label'] = Variable<String>(setLabel.value);
    }
    if (imagePath.present) {
      map['image_path'] = Variable<String>(imagePath.value);
    }
    if (originalImagePath.present) {
      map['original_image_path'] = Variable<String>(originalImagePath.value);
    }
    if (sheetQuality.present) {
      map['sheet_quality'] = Variable<double>(sheetQuality.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (scannedAt.present) {
      map['scanned_at'] = Variable<DateTime>(scannedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ScansCompanion(')
          ..write('id: $id, ')
          ..write('examId: $examId, ')
          ..write('examStudentId: $examStudentId, ')
          ..write('page: $page, ')
          ..write('setLabel: $setLabel, ')
          ..write('imagePath: $imagePath, ')
          ..write('originalImagePath: $originalImagePath, ')
          ..write('sheetQuality: $sheetQuality, ')
          ..write('status: $status, ')
          ..write('scannedAt: $scannedAt')
          ..write(')'))
        .toString();
  }
}

class $AnswersTable extends Answers with TableInfo<$AnswersTable, Answer> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AnswersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _scanIdMeta = const VerificationMeta('scanId');
  @override
  late final GeneratedColumn<int> scanId = GeneratedColumn<int>(
    'scan_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES scans (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _questionMeta = const VerificationMeta(
    'question',
  );
  @override
  late final GeneratedColumn<int> question = GeneratedColumn<int>(
    'question',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _detectedOptionsMeta = const VerificationMeta(
    'detectedOptions',
  );
  @override
  late final GeneratedColumn<String> detectedOptions = GeneratedColumn<String>(
    'detected_options',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _finalOptionsMeta = const VerificationMeta(
    'finalOptions',
  );
  @override
  late final GeneratedColumn<String> finalOptions = GeneratedColumn<String>(
    'final_options',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _fillScoresMeta = const VerificationMeta(
    'fillScores',
  );
  @override
  late final GeneratedColumn<String> fillScores = GeneratedColumn<String>(
    'fill_scores',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('blank'),
  );
  static const VerificationMeta _confidenceMeta = const VerificationMeta(
    'confidence',
  );
  @override
  late final GeneratedColumn<double> confidence = GeneratedColumn<double>(
    'confidence',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(1.0),
  );
  static const VerificationMeta _reviewedMeta = const VerificationMeta(
    'reviewed',
  );
  @override
  late final GeneratedColumn<bool> reviewed = GeneratedColumn<bool>(
    'reviewed',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("reviewed" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _flagMeta = const VerificationMeta('flag');
  @override
  late final GeneratedColumn<String> flag = GeneratedColumn<String>(
    'flag',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('none'),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    scanId,
    question,
    detectedOptions,
    finalOptions,
    fillScores,
    status,
    confidence,
    reviewed,
    flag,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'answers';
  @override
  VerificationContext validateIntegrity(
    Insertable<Answer> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('scan_id')) {
      context.handle(
        _scanIdMeta,
        scanId.isAcceptableOrUnknown(data['scan_id']!, _scanIdMeta),
      );
    } else if (isInserting) {
      context.missing(_scanIdMeta);
    }
    if (data.containsKey('question')) {
      context.handle(
        _questionMeta,
        question.isAcceptableOrUnknown(data['question']!, _questionMeta),
      );
    } else if (isInserting) {
      context.missing(_questionMeta);
    }
    if (data.containsKey('detected_options')) {
      context.handle(
        _detectedOptionsMeta,
        detectedOptions.isAcceptableOrUnknown(
          data['detected_options']!,
          _detectedOptionsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_detectedOptionsMeta);
    }
    if (data.containsKey('final_options')) {
      context.handle(
        _finalOptionsMeta,
        finalOptions.isAcceptableOrUnknown(
          data['final_options']!,
          _finalOptionsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_finalOptionsMeta);
    }
    if (data.containsKey('fill_scores')) {
      context.handle(
        _fillScoresMeta,
        fillScores.isAcceptableOrUnknown(data['fill_scores']!, _fillScoresMeta),
      );
    } else if (isInserting) {
      context.missing(_fillScoresMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('confidence')) {
      context.handle(
        _confidenceMeta,
        confidence.isAcceptableOrUnknown(data['confidence']!, _confidenceMeta),
      );
    }
    if (data.containsKey('reviewed')) {
      context.handle(
        _reviewedMeta,
        reviewed.isAcceptableOrUnknown(data['reviewed']!, _reviewedMeta),
      );
    }
    if (data.containsKey('flag')) {
      context.handle(
        _flagMeta,
        flag.isAcceptableOrUnknown(data['flag']!, _flagMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  List<Set<GeneratedColumn>> get uniqueKeys => [
    {scanId, question},
  ];
  @override
  Answer map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Answer(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      scanId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}scan_id'],
      )!,
      question: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}question'],
      )!,
      detectedOptions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}detected_options'],
      )!,
      finalOptions: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}final_options'],
      )!,
      fillScores: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}fill_scores'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      confidence: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}confidence'],
      )!,
      reviewed: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}reviewed'],
      )!,
      flag: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}flag'],
      )!,
    );
  }

  @override
  $AnswersTable createAlias(String alias) {
    return $AnswersTable(attachedDatabase, alias);
  }
}

class Answer extends DataClass implements Insertable<Answer> {
  final int id;
  final int scanId;
  final int question;

  /// JSON list of zero-based option indices detected by CV (`autoMark`).
  final String detectedOptions;

  /// JSON list of zero-based option indices after human review (`finalMark`).
  final String finalOptions;

  /// JSON list of disc coverage scores in [0..1] (`coverages`).
  final String fillScores;

  /// 'marked' | 'blank' | 'multiple' | 'ambiguous'
  final String status;

  /// Decision confidence margin from Stage 9.
  final double confidence;

  /// Whether a human confirmed or edited this answer during Stage 10 review.
  final bool reviewed;

  /// 'none' | 'multiple' | 'doubtful' | 'manual'
  final String flag;
  const Answer({
    required this.id,
    required this.scanId,
    required this.question,
    required this.detectedOptions,
    required this.finalOptions,
    required this.fillScores,
    required this.status,
    required this.confidence,
    required this.reviewed,
    required this.flag,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['scan_id'] = Variable<int>(scanId);
    map['question'] = Variable<int>(question);
    map['detected_options'] = Variable<String>(detectedOptions);
    map['final_options'] = Variable<String>(finalOptions);
    map['fill_scores'] = Variable<String>(fillScores);
    map['status'] = Variable<String>(status);
    map['confidence'] = Variable<double>(confidence);
    map['reviewed'] = Variable<bool>(reviewed);
    map['flag'] = Variable<String>(flag);
    return map;
  }

  AnswersCompanion toCompanion(bool nullToAbsent) {
    return AnswersCompanion(
      id: Value(id),
      scanId: Value(scanId),
      question: Value(question),
      detectedOptions: Value(detectedOptions),
      finalOptions: Value(finalOptions),
      fillScores: Value(fillScores),
      status: Value(status),
      confidence: Value(confidence),
      reviewed: Value(reviewed),
      flag: Value(flag),
    );
  }

  factory Answer.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Answer(
      id: serializer.fromJson<int>(json['id']),
      scanId: serializer.fromJson<int>(json['scanId']),
      question: serializer.fromJson<int>(json['question']),
      detectedOptions: serializer.fromJson<String>(json['detectedOptions']),
      finalOptions: serializer.fromJson<String>(json['finalOptions']),
      fillScores: serializer.fromJson<String>(json['fillScores']),
      status: serializer.fromJson<String>(json['status']),
      confidence: serializer.fromJson<double>(json['confidence']),
      reviewed: serializer.fromJson<bool>(json['reviewed']),
      flag: serializer.fromJson<String>(json['flag']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'scanId': serializer.toJson<int>(scanId),
      'question': serializer.toJson<int>(question),
      'detectedOptions': serializer.toJson<String>(detectedOptions),
      'finalOptions': serializer.toJson<String>(finalOptions),
      'fillScores': serializer.toJson<String>(fillScores),
      'status': serializer.toJson<String>(status),
      'confidence': serializer.toJson<double>(confidence),
      'reviewed': serializer.toJson<bool>(reviewed),
      'flag': serializer.toJson<String>(flag),
    };
  }

  Answer copyWith({
    int? id,
    int? scanId,
    int? question,
    String? detectedOptions,
    String? finalOptions,
    String? fillScores,
    String? status,
    double? confidence,
    bool? reviewed,
    String? flag,
  }) => Answer(
    id: id ?? this.id,
    scanId: scanId ?? this.scanId,
    question: question ?? this.question,
    detectedOptions: detectedOptions ?? this.detectedOptions,
    finalOptions: finalOptions ?? this.finalOptions,
    fillScores: fillScores ?? this.fillScores,
    status: status ?? this.status,
    confidence: confidence ?? this.confidence,
    reviewed: reviewed ?? this.reviewed,
    flag: flag ?? this.flag,
  );
  Answer copyWithCompanion(AnswersCompanion data) {
    return Answer(
      id: data.id.present ? data.id.value : this.id,
      scanId: data.scanId.present ? data.scanId.value : this.scanId,
      question: data.question.present ? data.question.value : this.question,
      detectedOptions: data.detectedOptions.present
          ? data.detectedOptions.value
          : this.detectedOptions,
      finalOptions: data.finalOptions.present
          ? data.finalOptions.value
          : this.finalOptions,
      fillScores: data.fillScores.present
          ? data.fillScores.value
          : this.fillScores,
      status: data.status.present ? data.status.value : this.status,
      confidence: data.confidence.present
          ? data.confidence.value
          : this.confidence,
      reviewed: data.reviewed.present ? data.reviewed.value : this.reviewed,
      flag: data.flag.present ? data.flag.value : this.flag,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Answer(')
          ..write('id: $id, ')
          ..write('scanId: $scanId, ')
          ..write('question: $question, ')
          ..write('detectedOptions: $detectedOptions, ')
          ..write('finalOptions: $finalOptions, ')
          ..write('fillScores: $fillScores, ')
          ..write('status: $status, ')
          ..write('confidence: $confidence, ')
          ..write('reviewed: $reviewed, ')
          ..write('flag: $flag')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    scanId,
    question,
    detectedOptions,
    finalOptions,
    fillScores,
    status,
    confidence,
    reviewed,
    flag,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Answer &&
          other.id == this.id &&
          other.scanId == this.scanId &&
          other.question == this.question &&
          other.detectedOptions == this.detectedOptions &&
          other.finalOptions == this.finalOptions &&
          other.fillScores == this.fillScores &&
          other.status == this.status &&
          other.confidence == this.confidence &&
          other.reviewed == this.reviewed &&
          other.flag == this.flag);
}

class AnswersCompanion extends UpdateCompanion<Answer> {
  final Value<int> id;
  final Value<int> scanId;
  final Value<int> question;
  final Value<String> detectedOptions;
  final Value<String> finalOptions;
  final Value<String> fillScores;
  final Value<String> status;
  final Value<double> confidence;
  final Value<bool> reviewed;
  final Value<String> flag;
  const AnswersCompanion({
    this.id = const Value.absent(),
    this.scanId = const Value.absent(),
    this.question = const Value.absent(),
    this.detectedOptions = const Value.absent(),
    this.finalOptions = const Value.absent(),
    this.fillScores = const Value.absent(),
    this.status = const Value.absent(),
    this.confidence = const Value.absent(),
    this.reviewed = const Value.absent(),
    this.flag = const Value.absent(),
  });
  AnswersCompanion.insert({
    this.id = const Value.absent(),
    required int scanId,
    required int question,
    required String detectedOptions,
    required String finalOptions,
    required String fillScores,
    this.status = const Value.absent(),
    this.confidence = const Value.absent(),
    this.reviewed = const Value.absent(),
    this.flag = const Value.absent(),
  }) : scanId = Value(scanId),
       question = Value(question),
       detectedOptions = Value(detectedOptions),
       finalOptions = Value(finalOptions),
       fillScores = Value(fillScores);
  static Insertable<Answer> custom({
    Expression<int>? id,
    Expression<int>? scanId,
    Expression<int>? question,
    Expression<String>? detectedOptions,
    Expression<String>? finalOptions,
    Expression<String>? fillScores,
    Expression<String>? status,
    Expression<double>? confidence,
    Expression<bool>? reviewed,
    Expression<String>? flag,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (scanId != null) 'scan_id': scanId,
      if (question != null) 'question': question,
      if (detectedOptions != null) 'detected_options': detectedOptions,
      if (finalOptions != null) 'final_options': finalOptions,
      if (fillScores != null) 'fill_scores': fillScores,
      if (status != null) 'status': status,
      if (confidence != null) 'confidence': confidence,
      if (reviewed != null) 'reviewed': reviewed,
      if (flag != null) 'flag': flag,
    });
  }

  AnswersCompanion copyWith({
    Value<int>? id,
    Value<int>? scanId,
    Value<int>? question,
    Value<String>? detectedOptions,
    Value<String>? finalOptions,
    Value<String>? fillScores,
    Value<String>? status,
    Value<double>? confidence,
    Value<bool>? reviewed,
    Value<String>? flag,
  }) {
    return AnswersCompanion(
      id: id ?? this.id,
      scanId: scanId ?? this.scanId,
      question: question ?? this.question,
      detectedOptions: detectedOptions ?? this.detectedOptions,
      finalOptions: finalOptions ?? this.finalOptions,
      fillScores: fillScores ?? this.fillScores,
      status: status ?? this.status,
      confidence: confidence ?? this.confidence,
      reviewed: reviewed ?? this.reviewed,
      flag: flag ?? this.flag,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (scanId.present) {
      map['scan_id'] = Variable<int>(scanId.value);
    }
    if (question.present) {
      map['question'] = Variable<int>(question.value);
    }
    if (detectedOptions.present) {
      map['detected_options'] = Variable<String>(detectedOptions.value);
    }
    if (finalOptions.present) {
      map['final_options'] = Variable<String>(finalOptions.value);
    }
    if (fillScores.present) {
      map['fill_scores'] = Variable<String>(fillScores.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (confidence.present) {
      map['confidence'] = Variable<double>(confidence.value);
    }
    if (reviewed.present) {
      map['reviewed'] = Variable<bool>(reviewed.value);
    }
    if (flag.present) {
      map['flag'] = Variable<String>(flag.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AnswersCompanion(')
          ..write('id: $id, ')
          ..write('scanId: $scanId, ')
          ..write('question: $question, ')
          ..write('detectedOptions: $detectedOptions, ')
          ..write('finalOptions: $finalOptions, ')
          ..write('fillScores: $fillScores, ')
          ..write('status: $status, ')
          ..write('confidence: $confidence, ')
          ..write('reviewed: $reviewed, ')
          ..write('flag: $flag')
          ..write(')'))
        .toString();
  }
}

class $ResultsTable extends Results with TableInfo<$ResultsTable, Result> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ResultsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _examStudentIdMeta = const VerificationMeta(
    'examStudentId',
  );
  @override
  late final GeneratedColumn<int> examStudentId = GeneratedColumn<int>(
    'exam_student_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'UNIQUE REFERENCES exam_students (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _correctMeta = const VerificationMeta(
    'correct',
  );
  @override
  late final GeneratedColumn<int> correct = GeneratedColumn<int>(
    'correct',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _wrongMeta = const VerificationMeta('wrong');
  @override
  late final GeneratedColumn<int> wrong = GeneratedColumn<int>(
    'wrong',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _blankMeta = const VerificationMeta('blank');
  @override
  late final GeneratedColumn<int> blank = GeneratedColumn<int>(
    'blank',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _cancelledMeta = const VerificationMeta(
    'cancelled',
  );
  @override
  late final GeneratedColumn<int> cancelled = GeneratedColumn<int>(
    'cancelled',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _scoreMeta = const VerificationMeta('score');
  @override
  late final GeneratedColumn<int> score = GeneratedColumn<int>(
    'score',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _maxScoreMeta = const VerificationMeta(
    'maxScore',
  );
  @override
  late final GeneratedColumn<int> maxScore = GeneratedColumn<int>(
    'max_score',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _approvedAtMeta = const VerificationMeta(
    'approvedAt',
  );
  @override
  late final GeneratedColumn<DateTime> approvedAt = GeneratedColumn<DateTime>(
    'approved_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    examStudentId,
    correct,
    wrong,
    blank,
    cancelled,
    score,
    maxScore,
    approvedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'results';
  @override
  VerificationContext validateIntegrity(
    Insertable<Result> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('exam_student_id')) {
      context.handle(
        _examStudentIdMeta,
        examStudentId.isAcceptableOrUnknown(
          data['exam_student_id']!,
          _examStudentIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_examStudentIdMeta);
    }
    if (data.containsKey('correct')) {
      context.handle(
        _correctMeta,
        correct.isAcceptableOrUnknown(data['correct']!, _correctMeta),
      );
    } else if (isInserting) {
      context.missing(_correctMeta);
    }
    if (data.containsKey('wrong')) {
      context.handle(
        _wrongMeta,
        wrong.isAcceptableOrUnknown(data['wrong']!, _wrongMeta),
      );
    } else if (isInserting) {
      context.missing(_wrongMeta);
    }
    if (data.containsKey('blank')) {
      context.handle(
        _blankMeta,
        blank.isAcceptableOrUnknown(data['blank']!, _blankMeta),
      );
    } else if (isInserting) {
      context.missing(_blankMeta);
    }
    if (data.containsKey('cancelled')) {
      context.handle(
        _cancelledMeta,
        cancelled.isAcceptableOrUnknown(data['cancelled']!, _cancelledMeta),
      );
    }
    if (data.containsKey('score')) {
      context.handle(
        _scoreMeta,
        score.isAcceptableOrUnknown(data['score']!, _scoreMeta),
      );
    } else if (isInserting) {
      context.missing(_scoreMeta);
    }
    if (data.containsKey('max_score')) {
      context.handle(
        _maxScoreMeta,
        maxScore.isAcceptableOrUnknown(data['max_score']!, _maxScoreMeta),
      );
    } else if (isInserting) {
      context.missing(_maxScoreMeta);
    }
    if (data.containsKey('approved_at')) {
      context.handle(
        _approvedAtMeta,
        approvedAt.isAcceptableOrUnknown(data['approved_at']!, _approvedAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Result map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Result(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      examStudentId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}exam_student_id'],
      )!,
      correct: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}correct'],
      )!,
      wrong: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}wrong'],
      )!,
      blank: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}blank'],
      )!,
      cancelled: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cancelled'],
      )!,
      score: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}score'],
      )!,
      maxScore: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}max_score'],
      )!,
      approvedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}approved_at'],
      ),
    );
  }

  @override
  $ResultsTable createAlias(String alias) {
    return $ResultsTable(attachedDatabase, alias);
  }
}

class Result extends DataClass implements Insertable<Result> {
  final int id;
  final int examStudentId;
  final int correct;
  final int wrong;
  final int blank;
  final int cancelled;

  /// Score in hundredths (e.g., 8550 = 85.50).
  final int score;

  /// Max possible score in hundredths.
  final int maxScore;
  final DateTime? approvedAt;
  const Result({
    required this.id,
    required this.examStudentId,
    required this.correct,
    required this.wrong,
    required this.blank,
    required this.cancelled,
    required this.score,
    required this.maxScore,
    this.approvedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['exam_student_id'] = Variable<int>(examStudentId);
    map['correct'] = Variable<int>(correct);
    map['wrong'] = Variable<int>(wrong);
    map['blank'] = Variable<int>(blank);
    map['cancelled'] = Variable<int>(cancelled);
    map['score'] = Variable<int>(score);
    map['max_score'] = Variable<int>(maxScore);
    if (!nullToAbsent || approvedAt != null) {
      map['approved_at'] = Variable<DateTime>(approvedAt);
    }
    return map;
  }

  ResultsCompanion toCompanion(bool nullToAbsent) {
    return ResultsCompanion(
      id: Value(id),
      examStudentId: Value(examStudentId),
      correct: Value(correct),
      wrong: Value(wrong),
      blank: Value(blank),
      cancelled: Value(cancelled),
      score: Value(score),
      maxScore: Value(maxScore),
      approvedAt: approvedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(approvedAt),
    );
  }

  factory Result.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Result(
      id: serializer.fromJson<int>(json['id']),
      examStudentId: serializer.fromJson<int>(json['examStudentId']),
      correct: serializer.fromJson<int>(json['correct']),
      wrong: serializer.fromJson<int>(json['wrong']),
      blank: serializer.fromJson<int>(json['blank']),
      cancelled: serializer.fromJson<int>(json['cancelled']),
      score: serializer.fromJson<int>(json['score']),
      maxScore: serializer.fromJson<int>(json['maxScore']),
      approvedAt: serializer.fromJson<DateTime?>(json['approvedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'examStudentId': serializer.toJson<int>(examStudentId),
      'correct': serializer.toJson<int>(correct),
      'wrong': serializer.toJson<int>(wrong),
      'blank': serializer.toJson<int>(blank),
      'cancelled': serializer.toJson<int>(cancelled),
      'score': serializer.toJson<int>(score),
      'maxScore': serializer.toJson<int>(maxScore),
      'approvedAt': serializer.toJson<DateTime?>(approvedAt),
    };
  }

  Result copyWith({
    int? id,
    int? examStudentId,
    int? correct,
    int? wrong,
    int? blank,
    int? cancelled,
    int? score,
    int? maxScore,
    Value<DateTime?> approvedAt = const Value.absent(),
  }) => Result(
    id: id ?? this.id,
    examStudentId: examStudentId ?? this.examStudentId,
    correct: correct ?? this.correct,
    wrong: wrong ?? this.wrong,
    blank: blank ?? this.blank,
    cancelled: cancelled ?? this.cancelled,
    score: score ?? this.score,
    maxScore: maxScore ?? this.maxScore,
    approvedAt: approvedAt.present ? approvedAt.value : this.approvedAt,
  );
  Result copyWithCompanion(ResultsCompanion data) {
    return Result(
      id: data.id.present ? data.id.value : this.id,
      examStudentId: data.examStudentId.present
          ? data.examStudentId.value
          : this.examStudentId,
      correct: data.correct.present ? data.correct.value : this.correct,
      wrong: data.wrong.present ? data.wrong.value : this.wrong,
      blank: data.blank.present ? data.blank.value : this.blank,
      cancelled: data.cancelled.present ? data.cancelled.value : this.cancelled,
      score: data.score.present ? data.score.value : this.score,
      maxScore: data.maxScore.present ? data.maxScore.value : this.maxScore,
      approvedAt: data.approvedAt.present
          ? data.approvedAt.value
          : this.approvedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Result(')
          ..write('id: $id, ')
          ..write('examStudentId: $examStudentId, ')
          ..write('correct: $correct, ')
          ..write('wrong: $wrong, ')
          ..write('blank: $blank, ')
          ..write('cancelled: $cancelled, ')
          ..write('score: $score, ')
          ..write('maxScore: $maxScore, ')
          ..write('approvedAt: $approvedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    examStudentId,
    correct,
    wrong,
    blank,
    cancelled,
    score,
    maxScore,
    approvedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Result &&
          other.id == this.id &&
          other.examStudentId == this.examStudentId &&
          other.correct == this.correct &&
          other.wrong == this.wrong &&
          other.blank == this.blank &&
          other.cancelled == this.cancelled &&
          other.score == this.score &&
          other.maxScore == this.maxScore &&
          other.approvedAt == this.approvedAt);
}

class ResultsCompanion extends UpdateCompanion<Result> {
  final Value<int> id;
  final Value<int> examStudentId;
  final Value<int> correct;
  final Value<int> wrong;
  final Value<int> blank;
  final Value<int> cancelled;
  final Value<int> score;
  final Value<int> maxScore;
  final Value<DateTime?> approvedAt;
  const ResultsCompanion({
    this.id = const Value.absent(),
    this.examStudentId = const Value.absent(),
    this.correct = const Value.absent(),
    this.wrong = const Value.absent(),
    this.blank = const Value.absent(),
    this.cancelled = const Value.absent(),
    this.score = const Value.absent(),
    this.maxScore = const Value.absent(),
    this.approvedAt = const Value.absent(),
  });
  ResultsCompanion.insert({
    this.id = const Value.absent(),
    required int examStudentId,
    required int correct,
    required int wrong,
    required int blank,
    this.cancelled = const Value.absent(),
    required int score,
    required int maxScore,
    this.approvedAt = const Value.absent(),
  }) : examStudentId = Value(examStudentId),
       correct = Value(correct),
       wrong = Value(wrong),
       blank = Value(blank),
       score = Value(score),
       maxScore = Value(maxScore);
  static Insertable<Result> custom({
    Expression<int>? id,
    Expression<int>? examStudentId,
    Expression<int>? correct,
    Expression<int>? wrong,
    Expression<int>? blank,
    Expression<int>? cancelled,
    Expression<int>? score,
    Expression<int>? maxScore,
    Expression<DateTime>? approvedAt,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (examStudentId != null) 'exam_student_id': examStudentId,
      if (correct != null) 'correct': correct,
      if (wrong != null) 'wrong': wrong,
      if (blank != null) 'blank': blank,
      if (cancelled != null) 'cancelled': cancelled,
      if (score != null) 'score': score,
      if (maxScore != null) 'max_score': maxScore,
      if (approvedAt != null) 'approved_at': approvedAt,
    });
  }

  ResultsCompanion copyWith({
    Value<int>? id,
    Value<int>? examStudentId,
    Value<int>? correct,
    Value<int>? wrong,
    Value<int>? blank,
    Value<int>? cancelled,
    Value<int>? score,
    Value<int>? maxScore,
    Value<DateTime?>? approvedAt,
  }) {
    return ResultsCompanion(
      id: id ?? this.id,
      examStudentId: examStudentId ?? this.examStudentId,
      correct: correct ?? this.correct,
      wrong: wrong ?? this.wrong,
      blank: blank ?? this.blank,
      cancelled: cancelled ?? this.cancelled,
      score: score ?? this.score,
      maxScore: maxScore ?? this.maxScore,
      approvedAt: approvedAt ?? this.approvedAt,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (examStudentId.present) {
      map['exam_student_id'] = Variable<int>(examStudentId.value);
    }
    if (correct.present) {
      map['correct'] = Variable<int>(correct.value);
    }
    if (wrong.present) {
      map['wrong'] = Variable<int>(wrong.value);
    }
    if (blank.present) {
      map['blank'] = Variable<int>(blank.value);
    }
    if (cancelled.present) {
      map['cancelled'] = Variable<int>(cancelled.value);
    }
    if (score.present) {
      map['score'] = Variable<int>(score.value);
    }
    if (maxScore.present) {
      map['max_score'] = Variable<int>(maxScore.value);
    }
    if (approvedAt.present) {
      map['approved_at'] = Variable<DateTime>(approvedAt.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ResultsCompanion(')
          ..write('id: $id, ')
          ..write('examStudentId: $examStudentId, ')
          ..write('correct: $correct, ')
          ..write('wrong: $wrong, ')
          ..write('blank: $blank, ')
          ..write('cancelled: $cancelled, ')
          ..write('score: $score, ')
          ..write('maxScore: $maxScore, ')
          ..write('approvedAt: $approvedAt')
          ..write(')'))
        .toString();
  }
}

class $MessagesTable extends Messages with TableInfo<$MessagesTable, Message> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $MessagesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
    'id',
    aliasedName,
    false,
    hasAutoIncrement: true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'PRIMARY KEY AUTOINCREMENT',
    ),
  );
  static const VerificationMeta _resultIdMeta = const VerificationMeta(
    'resultId',
  );
  @override
  late final GeneratedColumn<int> resultId = GeneratedColumn<int>(
    'result_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES results (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _channelMeta = const VerificationMeta(
    'channel',
  );
  @override
  late final GeneratedColumn<String> channel = GeneratedColumn<String>(
    'channel',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('whatsapp'),
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('pending'),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> updatedAt = GeneratedColumn<DateTime>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
    defaultValue: currentDateAndTime,
  );
  static const VerificationMeta _errorMeta = const VerificationMeta('error');
  @override
  late final GeneratedColumn<String> error = GeneratedColumn<String>(
    'error',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    resultId,
    channel,
    status,
    updatedAt,
    error,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'messages';
  @override
  VerificationContext validateIntegrity(
    Insertable<Message> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('result_id')) {
      context.handle(
        _resultIdMeta,
        resultId.isAcceptableOrUnknown(data['result_id']!, _resultIdMeta),
      );
    } else if (isInserting) {
      context.missing(_resultIdMeta);
    }
    if (data.containsKey('channel')) {
      context.handle(
        _channelMeta,
        channel.isAcceptableOrUnknown(data['channel']!, _channelMeta),
      );
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    }
    if (data.containsKey('error')) {
      context.handle(
        _errorMeta,
        error.isAcceptableOrUnknown(data['error']!, _errorMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Message map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Message(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      resultId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}result_id'],
      )!,
      channel: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}channel'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}updated_at'],
      )!,
      error: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}error'],
      ),
    );
  }

  @override
  $MessagesTable createAlias(String alias) {
    return $MessagesTable(attachedDatabase, alias);
  }
}

class Message extends DataClass implements Insertable<Message> {
  final int id;
  final int resultId;
  final String channel;

  /// 'pending' | 'opened' | 'sent' | 'failed'
  final String status;
  final DateTime updatedAt;
  final String? error;
  const Message({
    required this.id,
    required this.resultId,
    required this.channel,
    required this.status,
    required this.updatedAt,
    this.error,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['result_id'] = Variable<int>(resultId);
    map['channel'] = Variable<String>(channel);
    map['status'] = Variable<String>(status);
    map['updated_at'] = Variable<DateTime>(updatedAt);
    if (!nullToAbsent || error != null) {
      map['error'] = Variable<String>(error);
    }
    return map;
  }

  MessagesCompanion toCompanion(bool nullToAbsent) {
    return MessagesCompanion(
      id: Value(id),
      resultId: Value(resultId),
      channel: Value(channel),
      status: Value(status),
      updatedAt: Value(updatedAt),
      error: error == null && nullToAbsent
          ? const Value.absent()
          : Value(error),
    );
  }

  factory Message.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Message(
      id: serializer.fromJson<int>(json['id']),
      resultId: serializer.fromJson<int>(json['resultId']),
      channel: serializer.fromJson<String>(json['channel']),
      status: serializer.fromJson<String>(json['status']),
      updatedAt: serializer.fromJson<DateTime>(json['updatedAt']),
      error: serializer.fromJson<String?>(json['error']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'resultId': serializer.toJson<int>(resultId),
      'channel': serializer.toJson<String>(channel),
      'status': serializer.toJson<String>(status),
      'updatedAt': serializer.toJson<DateTime>(updatedAt),
      'error': serializer.toJson<String?>(error),
    };
  }

  Message copyWith({
    int? id,
    int? resultId,
    String? channel,
    String? status,
    DateTime? updatedAt,
    Value<String?> error = const Value.absent(),
  }) => Message(
    id: id ?? this.id,
    resultId: resultId ?? this.resultId,
    channel: channel ?? this.channel,
    status: status ?? this.status,
    updatedAt: updatedAt ?? this.updatedAt,
    error: error.present ? error.value : this.error,
  );
  Message copyWithCompanion(MessagesCompanion data) {
    return Message(
      id: data.id.present ? data.id.value : this.id,
      resultId: data.resultId.present ? data.resultId.value : this.resultId,
      channel: data.channel.present ? data.channel.value : this.channel,
      status: data.status.present ? data.status.value : this.status,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      error: data.error.present ? data.error.value : this.error,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Message(')
          ..write('id: $id, ')
          ..write('resultId: $resultId, ')
          ..write('channel: $channel, ')
          ..write('status: $status, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('error: $error')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, resultId, channel, status, updatedAt, error);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Message &&
          other.id == this.id &&
          other.resultId == this.resultId &&
          other.channel == this.channel &&
          other.status == this.status &&
          other.updatedAt == this.updatedAt &&
          other.error == this.error);
}

class MessagesCompanion extends UpdateCompanion<Message> {
  final Value<int> id;
  final Value<int> resultId;
  final Value<String> channel;
  final Value<String> status;
  final Value<DateTime> updatedAt;
  final Value<String?> error;
  const MessagesCompanion({
    this.id = const Value.absent(),
    this.resultId = const Value.absent(),
    this.channel = const Value.absent(),
    this.status = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.error = const Value.absent(),
  });
  MessagesCompanion.insert({
    this.id = const Value.absent(),
    required int resultId,
    this.channel = const Value.absent(),
    this.status = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.error = const Value.absent(),
  }) : resultId = Value(resultId);
  static Insertable<Message> custom({
    Expression<int>? id,
    Expression<int>? resultId,
    Expression<String>? channel,
    Expression<String>? status,
    Expression<DateTime>? updatedAt,
    Expression<String>? error,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (resultId != null) 'result_id': resultId,
      if (channel != null) 'channel': channel,
      if (status != null) 'status': status,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (error != null) 'error': error,
    });
  }

  MessagesCompanion copyWith({
    Value<int>? id,
    Value<int>? resultId,
    Value<String>? channel,
    Value<String>? status,
    Value<DateTime>? updatedAt,
    Value<String?>? error,
  }) {
    return MessagesCompanion(
      id: id ?? this.id,
      resultId: resultId ?? this.resultId,
      channel: channel ?? this.channel,
      status: status ?? this.status,
      updatedAt: updatedAt ?? this.updatedAt,
      error: error ?? this.error,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (resultId.present) {
      map['result_id'] = Variable<int>(resultId.value);
    }
    if (channel.present) {
      map['channel'] = Variable<String>(channel.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<DateTime>(updatedAt.value);
    }
    if (error.present) {
      map['error'] = Variable<String>(error.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('MessagesCompanion(')
          ..write('id: $id, ')
          ..write('resultId: $resultId, ')
          ..write('channel: $channel, ')
          ..write('status: $status, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('error: $error')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $CollegesTable colleges = $CollegesTable(this);
  late final $StudentsTable students = $StudentsTable(this);
  late final $ExamsTable exams = $ExamsTable(this);
  late final $ExamSectionsTable examSections = $ExamSectionsTable(this);
  late final $AnswerKeysTable answerKeys = $AnswerKeysTable(this);
  late final $ExamStudentsTable examStudents = $ExamStudentsTable(this);
  late final $ScansTable scans = $ScansTable(this);
  late final $AnswersTable answers = $AnswersTable(this);
  late final $ResultsTable results = $ResultsTable(this);
  late final $MessagesTable messages = $MessagesTable(this);
  late final Index idxScansExamStudent = Index(
    'idx_scans_exam_student',
    'CREATE INDEX idx_scans_exam_student ON scans (exam_id, exam_student_id)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    colleges,
    students,
    exams,
    examSections,
    answerKeys,
    examStudents,
    scans,
    answers,
    results,
    messages,
    idxScansExamStudent,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exams',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('exam_sections', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exams',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('answer_keys', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exams',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('exam_students', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'students',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('exam_students', kind: UpdateKind.update)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exams',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('scans', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exam_students',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('scans', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'scans',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('answers', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exam_students',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('results', kind: UpdateKind.delete)],
    ),
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'results',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('messages', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$CollegesTableCreateCompanionBuilder =
    CollegesCompanion Function({
      Value<int> id,
      required String name,
      Value<String?> logoPath,
      Value<String> address,
      Value<DateTime> updatedAt,
    });
typedef $$CollegesTableUpdateCompanionBuilder =
    CollegesCompanion Function({
      Value<int> id,
      Value<String> name,
      Value<String?> logoPath,
      Value<String> address,
      Value<DateTime> updatedAt,
    });

class $$CollegesTableFilterComposer
    extends Composer<_$AppDatabase, $CollegesTable> {
  $$CollegesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get logoPath => $composableBuilder(
    column: $table.logoPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$CollegesTableOrderingComposer
    extends Composer<_$AppDatabase, $CollegesTable> {
  $$CollegesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get logoPath => $composableBuilder(
    column: $table.logoPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get address => $composableBuilder(
    column: $table.address,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$CollegesTableAnnotationComposer
    extends Composer<_$AppDatabase, $CollegesTable> {
  $$CollegesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get logoPath =>
      $composableBuilder(column: $table.logoPath, builder: (column) => column);

  GeneratedColumn<String> get address =>
      $composableBuilder(column: $table.address, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);
}

class $$CollegesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $CollegesTable,
          College,
          $$CollegesTableFilterComposer,
          $$CollegesTableOrderingComposer,
          $$CollegesTableAnnotationComposer,
          $$CollegesTableCreateCompanionBuilder,
          $$CollegesTableUpdateCompanionBuilder,
          (College, BaseReferences<_$AppDatabase, $CollegesTable, College>),
          College,
          PrefetchHooks Function()
        > {
  $$CollegesTableTableManager(_$AppDatabase db, $CollegesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$CollegesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$CollegesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$CollegesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String?> logoPath = const Value.absent(),
                Value<String> address = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => CollegesCompanion(
                id: id,
                name: name,
                logoPath: logoPath,
                address: address,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String name,
                Value<String?> logoPath = const Value.absent(),
                Value<String> address = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => CollegesCompanion.insert(
                id: id,
                name: name,
                logoPath: logoPath,
                address: address,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$CollegesTable, College>(table),
                  BaseReferences<_$AppDatabase, $CollegesTable, College>(
                    db,
                    table,
                    e,
                  ),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$CollegesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $CollegesTable,
      College,
      $$CollegesTableFilterComposer,
      $$CollegesTableOrderingComposer,
      $$CollegesTableAnnotationComposer,
      $$CollegesTableCreateCompanionBuilder,
      $$CollegesTableUpdateCompanionBuilder,
      (College, BaseReferences<_$AppDatabase, $CollegesTable, College>),
      College,
      PrefetchHooks Function()
    >;
typedef $$StudentsTableCreateCompanionBuilder =
    StudentsCompanion Function({
      Value<int> id,
      required String pin,
      required String name,
      Value<String> year,
      Value<String> branch,
      Value<String> classSection,
      Value<String> parentPhone,
      Value<bool> consent,
      Value<String?> photoPath,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$StudentsTableUpdateCompanionBuilder =
    StudentsCompanion Function({
      Value<int> id,
      Value<String> pin,
      Value<String> name,
      Value<String> year,
      Value<String> branch,
      Value<String> classSection,
      Value<String> parentPhone,
      Value<bool> consent,
      Value<String?> photoPath,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$StudentsTableReferences
    extends BaseReferences<_$AppDatabase, $StudentsTable, Student> {
  $$StudentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ExamStudentsTable, List<ExamStudent>>
  _examStudentsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.examStudents,
    aliasName: 'students__id__exam_students__student_id',
  );

  $$ExamStudentsTableProcessedTableManager get examStudentsRefs {
    final manager = $$ExamStudentsTableTableManager(
      $_db,
      $_db.examStudents,
    ).filter((f) => f.studentId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_examStudentsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$StudentsTableFilterComposer
    extends Composer<_$AppDatabase, $StudentsTable> {
  $$StudentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pin => $composableBuilder(
    column: $table.pin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get branch => $composableBuilder(
    column: $table.branch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get classSection => $composableBuilder(
    column: $table.classSection,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get parentPhone => $composableBuilder(
    column: $table.parentPhone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get consent => $composableBuilder(
    column: $table.consent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> examStudentsRefs(
    Expression<bool> Function($$ExamStudentsTableFilterComposer f) f,
  ) {
    final $$ExamStudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.studentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableFilterComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StudentsTableOrderingComposer
    extends Composer<_$AppDatabase, $StudentsTable> {
  $$StudentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pin => $composableBuilder(
    column: $table.pin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get year => $composableBuilder(
    column: $table.year,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get branch => $composableBuilder(
    column: $table.branch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get classSection => $composableBuilder(
    column: $table.classSection,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get parentPhone => $composableBuilder(
    column: $table.parentPhone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get consent => $composableBuilder(
    column: $table.consent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$StudentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $StudentsTable> {
  $$StudentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get pin =>
      $composableBuilder(column: $table.pin, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get year =>
      $composableBuilder(column: $table.year, builder: (column) => column);

  GeneratedColumn<String> get branch =>
      $composableBuilder(column: $table.branch, builder: (column) => column);

  GeneratedColumn<String> get classSection => $composableBuilder(
    column: $table.classSection,
    builder: (column) => column,
  );

  GeneratedColumn<String> get parentPhone => $composableBuilder(
    column: $table.parentPhone,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get consent =>
      $composableBuilder(column: $table.consent, builder: (column) => column);

  GeneratedColumn<String> get photoPath =>
      $composableBuilder(column: $table.photoPath, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> examStudentsRefs<T extends Object>(
    Expression<T> Function($$ExamStudentsTableAnnotationComposer a) f,
  ) {
    final $$ExamStudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.studentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$StudentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $StudentsTable,
          Student,
          $$StudentsTableFilterComposer,
          $$StudentsTableOrderingComposer,
          $$StudentsTableAnnotationComposer,
          $$StudentsTableCreateCompanionBuilder,
          $$StudentsTableUpdateCompanionBuilder,
          (Student, $$StudentsTableReferences),
          Student,
          PrefetchHooks Function({bool examStudentsRefs})
        > {
  $$StudentsTableTableManager(_$AppDatabase db, $StudentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$StudentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$StudentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$StudentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> pin = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> year = const Value.absent(),
                Value<String> branch = const Value.absent(),
                Value<String> classSection = const Value.absent(),
                Value<String> parentPhone = const Value.absent(),
                Value<bool> consent = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StudentsCompanion(
                id: id,
                pin: pin,
                name: name,
                year: year,
                branch: branch,
                classSection: classSection,
                parentPhone: parentPhone,
                consent: consent,
                photoPath: photoPath,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String pin,
                required String name,
                Value<String> year = const Value.absent(),
                Value<String> branch = const Value.absent(),
                Value<String> classSection = const Value.absent(),
                Value<String> parentPhone = const Value.absent(),
                Value<bool> consent = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => StudentsCompanion.insert(
                id: id,
                pin: pin,
                name: name,
                year: year,
                branch: branch,
                classSection: classSection,
                parentPhone: parentPhone,
                consent: consent,
                photoPath: photoPath,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$StudentsTable, Student>(table),
                  $$StudentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({examStudentsRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [if (examStudentsRefs) db.examStudents],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (examStudentsRefs)
                    await $_getPrefetchedDataByColumns<
                      Student,
                      $StudentsTable,
                      ExamStudent,
                      $ExamStudentsTable
                    >(
                      currentTable: table,
                      referencedTable: $$StudentsTableReferences
                          ._examStudentsRefsTable(db),
                      managerFromTypedResult: (p0) => $$StudentsTableReferences(
                        db,
                        table,
                        p0,
                      ).examStudentsRefs,
                      currentColumn: 'id',
                      referencedColumn: 'student_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$StudentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $StudentsTable,
      Student,
      $$StudentsTableFilterComposer,
      $$StudentsTableOrderingComposer,
      $$StudentsTableAnnotationComposer,
      $$StudentsTableCreateCompanionBuilder,
      $$StudentsTableUpdateCompanionBuilder,
      (Student, $$StudentsTableReferences),
      Student,
      PrefetchHooks Function({bool examStudentsRefs})
    >;
typedef $$ExamsTableCreateCompanionBuilder =
    ExamsCompanion Function({
      Value<int> id,
      required String code,
      required String name,
      Value<String> type,
      required String subject,
      required DateTime examDate,
      required int questionCount,
      required int optionCount,
      Value<int> setCount,
      Value<String> codeType,
      Value<bool> includePhoto,
      Value<int> layoutVersion,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });
typedef $$ExamsTableUpdateCompanionBuilder =
    ExamsCompanion Function({
      Value<int> id,
      Value<String> code,
      Value<String> name,
      Value<String> type,
      Value<String> subject,
      Value<DateTime> examDate,
      Value<int> questionCount,
      Value<int> optionCount,
      Value<int> setCount,
      Value<String> codeType,
      Value<bool> includePhoto,
      Value<int> layoutVersion,
      Value<String> status,
      Value<DateTime> createdAt,
      Value<DateTime> updatedAt,
    });

final class $$ExamsTableReferences
    extends BaseReferences<_$AppDatabase, $ExamsTable, Exam> {
  $$ExamsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static MultiTypedResultKey<$ExamSectionsTable, List<ExamSection>>
  _examSectionsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.examSections,
    aliasName: 'exams__id__exam_sections__exam_id',
  );

  $$ExamSectionsTableProcessedTableManager get examSectionsRefs {
    final manager = $$ExamSectionsTableTableManager(
      $_db,
      $_db.examSections,
    ).filter((f) => f.examId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_examSectionsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$AnswerKeysTable, List<AnswerKey>>
  _answerKeysRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.answerKeys,
    aliasName: 'exams__id__answer_keys__exam_id',
  );

  $$AnswerKeysTableProcessedTableManager get answerKeysRefs {
    final manager = $$AnswerKeysTableTableManager(
      $_db,
      $_db.answerKeys,
    ).filter((f) => f.examId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_answerKeysRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ExamStudentsTable, List<ExamStudent>>
  _examStudentsRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.examStudents,
    aliasName: 'exams__id__exam_students__exam_id',
  );

  $$ExamStudentsTableProcessedTableManager get examStudentsRefs {
    final manager = $$ExamStudentsTableTableManager(
      $_db,
      $_db.examStudents,
    ).filter((f) => f.examId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_examStudentsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ScansTable, List<Scan>> _scansRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.scans,
    aliasName: 'exams__id__scans__exam_id',
  );

  $$ScansTableProcessedTableManager get scansRefs {
    final manager = $$ScansTableTableManager(
      $_db,
      $_db.scans,
    ).filter((f) => f.examId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_scansRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ExamsTableFilterComposer extends Composer<_$AppDatabase, $ExamsTable> {
  $$ExamsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get examDate => $composableBuilder(
    column: $table.examDate,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get questionCount => $composableBuilder(
    column: $table.questionCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get optionCount => $composableBuilder(
    column: $table.optionCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get setCount => $composableBuilder(
    column: $table.setCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get codeType => $composableBuilder(
    column: $table.codeType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get includePhoto => $composableBuilder(
    column: $table.includePhoto,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get layoutVersion => $composableBuilder(
    column: $table.layoutVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> examSectionsRefs(
    Expression<bool> Function($$ExamSectionsTableFilterComposer f) f,
  ) {
    final $$ExamSectionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.examSections,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamSectionsTableFilterComposer(
            $db: $db,
            $table: $db.examSections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> answerKeysRefs(
    Expression<bool> Function($$AnswerKeysTableFilterComposer f) f,
  ) {
    final $$AnswerKeysTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.answerKeys,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnswerKeysTableFilterComposer(
            $db: $db,
            $table: $db.answerKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> examStudentsRefs(
    Expression<bool> Function($$ExamStudentsTableFilterComposer f) f,
  ) {
    final $$ExamStudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableFilterComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> scansRefs(
    Expression<bool> Function($$ScansTableFilterComposer f) f,
  ) {
    final $$ScansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableFilterComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExamsTableOrderingComposer
    extends Composer<_$AppDatabase, $ExamsTable> {
  $$ExamsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get type => $composableBuilder(
    column: $table.type,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get subject => $composableBuilder(
    column: $table.subject,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get examDate => $composableBuilder(
    column: $table.examDate,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get questionCount => $composableBuilder(
    column: $table.questionCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get optionCount => $composableBuilder(
    column: $table.optionCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get setCount => $composableBuilder(
    column: $table.setCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get codeType => $composableBuilder(
    column: $table.codeType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get includePhoto => $composableBuilder(
    column: $table.includePhoto,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get layoutVersion => $composableBuilder(
    column: $table.layoutVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ExamsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExamsTable> {
  $$ExamsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<String> get type =>
      $composableBuilder(column: $table.type, builder: (column) => column);

  GeneratedColumn<String> get subject =>
      $composableBuilder(column: $table.subject, builder: (column) => column);

  GeneratedColumn<DateTime> get examDate =>
      $composableBuilder(column: $table.examDate, builder: (column) => column);

  GeneratedColumn<int> get questionCount => $composableBuilder(
    column: $table.questionCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get optionCount => $composableBuilder(
    column: $table.optionCount,
    builder: (column) => column,
  );

  GeneratedColumn<int> get setCount =>
      $composableBuilder(column: $table.setCount, builder: (column) => column);

  GeneratedColumn<String> get codeType =>
      $composableBuilder(column: $table.codeType, builder: (column) => column);

  GeneratedColumn<bool> get includePhoto => $composableBuilder(
    column: $table.includePhoto,
    builder: (column) => column,
  );

  GeneratedColumn<int> get layoutVersion => $composableBuilder(
    column: $table.layoutVersion,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> examSectionsRefs<T extends Object>(
    Expression<T> Function($$ExamSectionsTableAnnotationComposer a) f,
  ) {
    final $$ExamSectionsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.examSections,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamSectionsTableAnnotationComposer(
            $db: $db,
            $table: $db.examSections,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> answerKeysRefs<T extends Object>(
    Expression<T> Function($$AnswerKeysTableAnnotationComposer a) f,
  ) {
    final $$AnswerKeysTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.answerKeys,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnswerKeysTableAnnotationComposer(
            $db: $db,
            $table: $db.answerKeys,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> examStudentsRefs<T extends Object>(
    Expression<T> Function($$ExamStudentsTableAnnotationComposer a) f,
  ) {
    final $$ExamStudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> scansRefs<T extends Object>(
    Expression<T> Function($$ScansTableAnnotationComposer a) f,
  ) {
    final $$ScansTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.examId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableAnnotationComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExamsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExamsTable,
          Exam,
          $$ExamsTableFilterComposer,
          $$ExamsTableOrderingComposer,
          $$ExamsTableAnnotationComposer,
          $$ExamsTableCreateCompanionBuilder,
          $$ExamsTableUpdateCompanionBuilder,
          (Exam, $$ExamsTableReferences),
          Exam,
          PrefetchHooks Function({
            bool examSectionsRefs,
            bool answerKeysRefs,
            bool examStudentsRefs,
            bool scansRefs,
          })
        > {
  $$ExamsTableTableManager(_$AppDatabase db, $ExamsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExamsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExamsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExamsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> code = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<String> type = const Value.absent(),
                Value<String> subject = const Value.absent(),
                Value<DateTime> examDate = const Value.absent(),
                Value<int> questionCount = const Value.absent(),
                Value<int> optionCount = const Value.absent(),
                Value<int> setCount = const Value.absent(),
                Value<String> codeType = const Value.absent(),
                Value<bool> includePhoto = const Value.absent(),
                Value<int> layoutVersion = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => ExamsCompanion(
                id: id,
                code: code,
                name: name,
                type: type,
                subject: subject,
                examDate: examDate,
                questionCount: questionCount,
                optionCount: optionCount,
                setCount: setCount,
                codeType: codeType,
                includePhoto: includePhoto,
                layoutVersion: layoutVersion,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required String code,
                required String name,
                Value<String> type = const Value.absent(),
                required String subject,
                required DateTime examDate,
                required int questionCount,
                required int optionCount,
                Value<int> setCount = const Value.absent(),
                Value<String> codeType = const Value.absent(),
                Value<bool> includePhoto = const Value.absent(),
                Value<int> layoutVersion = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
              }) => ExamsCompanion.insert(
                id: id,
                code: code,
                name: name,
                type: type,
                subject: subject,
                examDate: examDate,
                questionCount: questionCount,
                optionCount: optionCount,
                setCount: setCount,
                codeType: codeType,
                includePhoto: includePhoto,
                layoutVersion: layoutVersion,
                status: status,
                createdAt: createdAt,
                updatedAt: updatedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExamsTable, Exam>(table),
                  $$ExamsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                examSectionsRefs = false,
                answerKeysRefs = false,
                examStudentsRefs = false,
                scansRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (examSectionsRefs) db.examSections,
                    if (answerKeysRefs) db.answerKeys,
                    if (examStudentsRefs) db.examStudents,
                    if (scansRefs) db.scans,
                  ],
                  addJoins: null,
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (examSectionsRefs)
                        await $_getPrefetchedDataByColumns<
                          Exam,
                          $ExamsTable,
                          ExamSection,
                          $ExamSectionsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamsTableReferences
                              ._examSectionsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamsTableReferences(
                                db,
                                table,
                                p0,
                              ).examSectionsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'exam_id',
                          typedResults: items,
                        ),
                      if (answerKeysRefs)
                        await $_getPrefetchedDataByColumns<
                          Exam,
                          $ExamsTable,
                          AnswerKey,
                          $AnswerKeysTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamsTableReferences
                              ._answerKeysRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamsTableReferences(
                                db,
                                table,
                                p0,
                              ).answerKeysRefs,
                          currentColumn: 'id',
                          referencedColumn: 'exam_id',
                          typedResults: items,
                        ),
                      if (examStudentsRefs)
                        await $_getPrefetchedDataByColumns<
                          Exam,
                          $ExamsTable,
                          ExamStudent,
                          $ExamStudentsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamsTableReferences
                              ._examStudentsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamsTableReferences(
                                db,
                                table,
                                p0,
                              ).examStudentsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'exam_id',
                          typedResults: items,
                        ),
                      if (scansRefs)
                        await $_getPrefetchedDataByColumns<
                          Exam,
                          $ExamsTable,
                          Scan,
                          $ScansTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamsTableReferences
                              ._scansRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamsTableReferences(db, table, p0).scansRefs,
                          currentColumn: 'id',
                          referencedColumn: 'exam_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ExamsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExamsTable,
      Exam,
      $$ExamsTableFilterComposer,
      $$ExamsTableOrderingComposer,
      $$ExamsTableAnnotationComposer,
      $$ExamsTableCreateCompanionBuilder,
      $$ExamsTableUpdateCompanionBuilder,
      (Exam, $$ExamsTableReferences),
      Exam,
      PrefetchHooks Function({
        bool examSectionsRefs,
        bool answerKeysRefs,
        bool examStudentsRefs,
        bool scansRefs,
      })
    >;
typedef $$ExamSectionsTableCreateCompanionBuilder =
    ExamSectionsCompanion Function({
      Value<int> id,
      required int examId,
      required String name,
      required int fromQ,
      required int toQ,
      required int marksCorrect,
      Value<int> marksNegative,
    });
typedef $$ExamSectionsTableUpdateCompanionBuilder =
    ExamSectionsCompanion Function({
      Value<int> id,
      Value<int> examId,
      Value<String> name,
      Value<int> fromQ,
      Value<int> toQ,
      Value<int> marksCorrect,
      Value<int> marksNegative,
    });

final class $$ExamSectionsTableReferences
    extends BaseReferences<_$AppDatabase, $ExamSectionsTable, ExamSection> {
  $$ExamSectionsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamsTable _examIdTable(_$AppDatabase db) =>
      db.exams.createAlias('exam_sections__exam_id__exams__id');

  $$ExamsTableProcessedTableManager get examId {
    final $_column = $_itemColumn<int>('exam_id')!;

    final manager = $$ExamsTableTableManager(
      $_db,
      $_db.exams,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_examIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$ExamSectionsTableFilterComposer
    extends Composer<_$AppDatabase, $ExamSectionsTable> {
  $$ExamSectionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fromQ => $composableBuilder(
    column: $table.fromQ,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get toQ => $composableBuilder(
    column: $table.toQ,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get marksCorrect => $composableBuilder(
    column: $table.marksCorrect,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get marksNegative => $composableBuilder(
    column: $table.marksNegative,
    builder: (column) => ColumnFilters(column),
  );

  $$ExamsTableFilterComposer get examId {
    final $$ExamsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableFilterComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamSectionsTableOrderingComposer
    extends Composer<_$AppDatabase, $ExamSectionsTable> {
  $$ExamSectionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get name => $composableBuilder(
    column: $table.name,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fromQ => $composableBuilder(
    column: $table.fromQ,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get toQ => $composableBuilder(
    column: $table.toQ,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get marksCorrect => $composableBuilder(
    column: $table.marksCorrect,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get marksNegative => $composableBuilder(
    column: $table.marksNegative,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExamsTableOrderingComposer get examId {
    final $$ExamsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableOrderingComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamSectionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExamSectionsTable> {
  $$ExamSectionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get name =>
      $composableBuilder(column: $table.name, builder: (column) => column);

  GeneratedColumn<int> get fromQ =>
      $composableBuilder(column: $table.fromQ, builder: (column) => column);

  GeneratedColumn<int> get toQ =>
      $composableBuilder(column: $table.toQ, builder: (column) => column);

  GeneratedColumn<int> get marksCorrect => $composableBuilder(
    column: $table.marksCorrect,
    builder: (column) => column,
  );

  GeneratedColumn<int> get marksNegative => $composableBuilder(
    column: $table.marksNegative,
    builder: (column) => column,
  );

  $$ExamsTableAnnotationComposer get examId {
    final $$ExamsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableAnnotationComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamSectionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExamSectionsTable,
          ExamSection,
          $$ExamSectionsTableFilterComposer,
          $$ExamSectionsTableOrderingComposer,
          $$ExamSectionsTableAnnotationComposer,
          $$ExamSectionsTableCreateCompanionBuilder,
          $$ExamSectionsTableUpdateCompanionBuilder,
          (ExamSection, $$ExamSectionsTableReferences),
          ExamSection,
          PrefetchHooks Function({bool examId})
        > {
  $$ExamSectionsTableTableManager(_$AppDatabase db, $ExamSectionsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExamSectionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExamSectionsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExamSectionsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> examId = const Value.absent(),
                Value<String> name = const Value.absent(),
                Value<int> fromQ = const Value.absent(),
                Value<int> toQ = const Value.absent(),
                Value<int> marksCorrect = const Value.absent(),
                Value<int> marksNegative = const Value.absent(),
              }) => ExamSectionsCompanion(
                id: id,
                examId: examId,
                name: name,
                fromQ: fromQ,
                toQ: toQ,
                marksCorrect: marksCorrect,
                marksNegative: marksNegative,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int examId,
                required String name,
                required int fromQ,
                required int toQ,
                required int marksCorrect,
                Value<int> marksNegative = const Value.absent(),
              }) => ExamSectionsCompanion.insert(
                id: id,
                examId: examId,
                name: name,
                fromQ: fromQ,
                toQ: toQ,
                marksCorrect: marksCorrect,
                marksNegative: marksNegative,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExamSectionsTable, ExamSection>(table),
                  $$ExamSectionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({examId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (examId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.examId,
                                referencedTable: $$ExamSectionsTableReferences
                                    ._examIdTable(db),
                                referencedColumn: $$ExamSectionsTableReferences
                                    ._examIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$ExamSectionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExamSectionsTable,
      ExamSection,
      $$ExamSectionsTableFilterComposer,
      $$ExamSectionsTableOrderingComposer,
      $$ExamSectionsTableAnnotationComposer,
      $$ExamSectionsTableCreateCompanionBuilder,
      $$ExamSectionsTableUpdateCompanionBuilder,
      (ExamSection, $$ExamSectionsTableReferences),
      ExamSection,
      PrefetchHooks Function({bool examId})
    >;
typedef $$AnswerKeysTableCreateCompanionBuilder =
    AnswerKeysCompanion Function({
      Value<int> id,
      required int examId,
      required String setName,
      required int question,
      required String correctOptions,
      Value<bool> cancelled,
    });
typedef $$AnswerKeysTableUpdateCompanionBuilder =
    AnswerKeysCompanion Function({
      Value<int> id,
      Value<int> examId,
      Value<String> setName,
      Value<int> question,
      Value<String> correctOptions,
      Value<bool> cancelled,
    });

final class $$AnswerKeysTableReferences
    extends BaseReferences<_$AppDatabase, $AnswerKeysTable, AnswerKey> {
  $$AnswerKeysTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamsTable _examIdTable(_$AppDatabase db) =>
      db.exams.createAlias('answer_keys__exam_id__exams__id');

  $$ExamsTableProcessedTableManager get examId {
    final $_column = $_itemColumn<int>('exam_id')!;

    final manager = $$ExamsTableTableManager(
      $_db,
      $_db.exams,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_examIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AnswerKeysTableFilterComposer
    extends Composer<_$AppDatabase, $AnswerKeysTable> {
  $$AnswerKeysTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get setName => $composableBuilder(
    column: $table.setName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get question => $composableBuilder(
    column: $table.question,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get correctOptions => $composableBuilder(
    column: $table.correctOptions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get cancelled => $composableBuilder(
    column: $table.cancelled,
    builder: (column) => ColumnFilters(column),
  );

  $$ExamsTableFilterComposer get examId {
    final $$ExamsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableFilterComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnswerKeysTableOrderingComposer
    extends Composer<_$AppDatabase, $AnswerKeysTable> {
  $$AnswerKeysTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get setName => $composableBuilder(
    column: $table.setName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get question => $composableBuilder(
    column: $table.question,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get correctOptions => $composableBuilder(
    column: $table.correctOptions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get cancelled => $composableBuilder(
    column: $table.cancelled,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExamsTableOrderingComposer get examId {
    final $$ExamsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableOrderingComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnswerKeysTableAnnotationComposer
    extends Composer<_$AppDatabase, $AnswerKeysTable> {
  $$AnswerKeysTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get setName =>
      $composableBuilder(column: $table.setName, builder: (column) => column);

  GeneratedColumn<int> get question =>
      $composableBuilder(column: $table.question, builder: (column) => column);

  GeneratedColumn<String> get correctOptions => $composableBuilder(
    column: $table.correctOptions,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get cancelled =>
      $composableBuilder(column: $table.cancelled, builder: (column) => column);

  $$ExamsTableAnnotationComposer get examId {
    final $$ExamsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableAnnotationComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnswerKeysTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AnswerKeysTable,
          AnswerKey,
          $$AnswerKeysTableFilterComposer,
          $$AnswerKeysTableOrderingComposer,
          $$AnswerKeysTableAnnotationComposer,
          $$AnswerKeysTableCreateCompanionBuilder,
          $$AnswerKeysTableUpdateCompanionBuilder,
          (AnswerKey, $$AnswerKeysTableReferences),
          AnswerKey,
          PrefetchHooks Function({bool examId})
        > {
  $$AnswerKeysTableTableManager(_$AppDatabase db, $AnswerKeysTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AnswerKeysTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AnswerKeysTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AnswerKeysTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> examId = const Value.absent(),
                Value<String> setName = const Value.absent(),
                Value<int> question = const Value.absent(),
                Value<String> correctOptions = const Value.absent(),
                Value<bool> cancelled = const Value.absent(),
              }) => AnswerKeysCompanion(
                id: id,
                examId: examId,
                setName: setName,
                question: question,
                correctOptions: correctOptions,
                cancelled: cancelled,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int examId,
                required String setName,
                required int question,
                required String correctOptions,
                Value<bool> cancelled = const Value.absent(),
              }) => AnswerKeysCompanion.insert(
                id: id,
                examId: examId,
                setName: setName,
                question: question,
                correctOptions: correctOptions,
                cancelled: cancelled,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AnswerKeysTable, AnswerKey>(table),
                  $$AnswerKeysTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({examId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (examId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.examId,
                                referencedTable: $$AnswerKeysTableReferences
                                    ._examIdTable(db),
                                referencedColumn: $$AnswerKeysTableReferences
                                    ._examIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AnswerKeysTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AnswerKeysTable,
      AnswerKey,
      $$AnswerKeysTableFilterComposer,
      $$AnswerKeysTableOrderingComposer,
      $$AnswerKeysTableAnnotationComposer,
      $$AnswerKeysTableCreateCompanionBuilder,
      $$AnswerKeysTableUpdateCompanionBuilder,
      (AnswerKey, $$AnswerKeysTableReferences),
      AnswerKey,
      PrefetchHooks Function({bool examId})
    >;
typedef $$ExamStudentsTableCreateCompanionBuilder =
    ExamStudentsCompanion Function({
      Value<int> id,
      required int examId,
      Value<int?> studentId,
      required String code,
      Value<bool> isSpare,
      Value<String> snapshotPin,
      Value<String> snapshotName,
      Value<String> snapshotYear,
      Value<String> snapshotBranch,
      Value<String> snapshotSection,
      Value<String> snapshotRoom,
      Value<String> snapshotParentPhone,
      Value<bool> snapshotConsent,
      Value<String?> snapshotPhotoPath,
    });
typedef $$ExamStudentsTableUpdateCompanionBuilder =
    ExamStudentsCompanion Function({
      Value<int> id,
      Value<int> examId,
      Value<int?> studentId,
      Value<String> code,
      Value<bool> isSpare,
      Value<String> snapshotPin,
      Value<String> snapshotName,
      Value<String> snapshotYear,
      Value<String> snapshotBranch,
      Value<String> snapshotSection,
      Value<String> snapshotRoom,
      Value<String> snapshotParentPhone,
      Value<bool> snapshotConsent,
      Value<String?> snapshotPhotoPath,
    });

final class $$ExamStudentsTableReferences
    extends BaseReferences<_$AppDatabase, $ExamStudentsTable, ExamStudent> {
  $$ExamStudentsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamsTable _examIdTable(_$AppDatabase db) =>
      db.exams.createAlias('exam_students__exam_id__exams__id');

  $$ExamsTableProcessedTableManager get examId {
    final $_column = $_itemColumn<int>('exam_id')!;

    final manager = $$ExamsTableTableManager(
      $_db,
      $_db.exams,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_examIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $StudentsTable _studentIdTable(_$AppDatabase db) =>
      db.students.createAlias('exam_students__student_id__students__id');

  $$StudentsTableProcessedTableManager? get studentId {
    final $_column = $_itemColumn<int>('student_id');
    if ($_column == null) return null;
    final manager = $$StudentsTableTableManager(
      $_db,
      $_db.students,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_studentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$ScansTable, List<Scan>> _scansRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.scans,
    aliasName: 'exam_students__id__scans__exam_student_id',
  );

  $$ScansTableProcessedTableManager get scansRefs {
    final manager = $$ScansTableTableManager(
      $_db,
      $_db.scans,
    ).filter((f) => f.examStudentId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_scansRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }

  static MultiTypedResultKey<$ResultsTable, List<Result>> _resultsRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.results,
    aliasName: 'exam_students__id__results__exam_student_id',
  );

  $$ResultsTableProcessedTableManager get resultsRefs {
    final manager = $$ResultsTableTableManager(
      $_db,
      $_db.results,
    ).filter((f) => f.examStudentId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_resultsRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ExamStudentsTableFilterComposer
    extends Composer<_$AppDatabase, $ExamStudentsTable> {
  $$ExamStudentsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isSpare => $composableBuilder(
    column: $table.isSpare,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotPin => $composableBuilder(
    column: $table.snapshotPin,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotName => $composableBuilder(
    column: $table.snapshotName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotYear => $composableBuilder(
    column: $table.snapshotYear,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotBranch => $composableBuilder(
    column: $table.snapshotBranch,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotSection => $composableBuilder(
    column: $table.snapshotSection,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotRoom => $composableBuilder(
    column: $table.snapshotRoom,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotParentPhone => $composableBuilder(
    column: $table.snapshotParentPhone,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get snapshotConsent => $composableBuilder(
    column: $table.snapshotConsent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get snapshotPhotoPath => $composableBuilder(
    column: $table.snapshotPhotoPath,
    builder: (column) => ColumnFilters(column),
  );

  $$ExamsTableFilterComposer get examId {
    final $$ExamsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableFilterComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableFilterComposer get studentId {
    final $$StudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableFilterComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> scansRefs(
    Expression<bool> Function($$ScansTableFilterComposer f) f,
  ) {
    final $$ScansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.examStudentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableFilterComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<bool> resultsRefs(
    Expression<bool> Function($$ResultsTableFilterComposer f) f,
  ) {
    final $$ResultsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.results,
      getReferencedColumn: (t) => t.examStudentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ResultsTableFilterComposer(
            $db: $db,
            $table: $db.results,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExamStudentsTableOrderingComposer
    extends Composer<_$AppDatabase, $ExamStudentsTable> {
  $$ExamStudentsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get code => $composableBuilder(
    column: $table.code,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isSpare => $composableBuilder(
    column: $table.isSpare,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotPin => $composableBuilder(
    column: $table.snapshotPin,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotName => $composableBuilder(
    column: $table.snapshotName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotYear => $composableBuilder(
    column: $table.snapshotYear,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotBranch => $composableBuilder(
    column: $table.snapshotBranch,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotSection => $composableBuilder(
    column: $table.snapshotSection,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotRoom => $composableBuilder(
    column: $table.snapshotRoom,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotParentPhone => $composableBuilder(
    column: $table.snapshotParentPhone,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get snapshotConsent => $composableBuilder(
    column: $table.snapshotConsent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get snapshotPhotoPath => $composableBuilder(
    column: $table.snapshotPhotoPath,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExamsTableOrderingComposer get examId {
    final $$ExamsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableOrderingComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableOrderingComposer get studentId {
    final $$StudentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableOrderingComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ExamStudentsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExamStudentsTable> {
  $$ExamStudentsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get code =>
      $composableBuilder(column: $table.code, builder: (column) => column);

  GeneratedColumn<bool> get isSpare =>
      $composableBuilder(column: $table.isSpare, builder: (column) => column);

  GeneratedColumn<String> get snapshotPin => $composableBuilder(
    column: $table.snapshotPin,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotName => $composableBuilder(
    column: $table.snapshotName,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotYear => $composableBuilder(
    column: $table.snapshotYear,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotBranch => $composableBuilder(
    column: $table.snapshotBranch,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotSection => $composableBuilder(
    column: $table.snapshotSection,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotRoom => $composableBuilder(
    column: $table.snapshotRoom,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotParentPhone => $composableBuilder(
    column: $table.snapshotParentPhone,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get snapshotConsent => $composableBuilder(
    column: $table.snapshotConsent,
    builder: (column) => column,
  );

  GeneratedColumn<String> get snapshotPhotoPath => $composableBuilder(
    column: $table.snapshotPhotoPath,
    builder: (column) => column,
  );

  $$ExamsTableAnnotationComposer get examId {
    final $$ExamsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableAnnotationComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$StudentsTableAnnotationComposer get studentId {
    final $$StudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.studentId,
      referencedTable: $db.students,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$StudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.students,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> scansRefs<T extends Object>(
    Expression<T> Function($$ScansTableAnnotationComposer a) f,
  ) {
    final $$ScansTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.examStudentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableAnnotationComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }

  Expression<T> resultsRefs<T extends Object>(
    Expression<T> Function($$ResultsTableAnnotationComposer a) f,
  ) {
    final $$ResultsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.results,
      getReferencedColumn: (t) => t.examStudentId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ResultsTableAnnotationComposer(
            $db: $db,
            $table: $db.results,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExamStudentsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExamStudentsTable,
          ExamStudent,
          $$ExamStudentsTableFilterComposer,
          $$ExamStudentsTableOrderingComposer,
          $$ExamStudentsTableAnnotationComposer,
          $$ExamStudentsTableCreateCompanionBuilder,
          $$ExamStudentsTableUpdateCompanionBuilder,
          (ExamStudent, $$ExamStudentsTableReferences),
          ExamStudent,
          PrefetchHooks Function({
            bool examId,
            bool studentId,
            bool scansRefs,
            bool resultsRefs,
          })
        > {
  $$ExamStudentsTableTableManager(_$AppDatabase db, $ExamStudentsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExamStudentsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExamStudentsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ExamStudentsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> examId = const Value.absent(),
                Value<int?> studentId = const Value.absent(),
                Value<String> code = const Value.absent(),
                Value<bool> isSpare = const Value.absent(),
                Value<String> snapshotPin = const Value.absent(),
                Value<String> snapshotName = const Value.absent(),
                Value<String> snapshotYear = const Value.absent(),
                Value<String> snapshotBranch = const Value.absent(),
                Value<String> snapshotSection = const Value.absent(),
                Value<String> snapshotRoom = const Value.absent(),
                Value<String> snapshotParentPhone = const Value.absent(),
                Value<bool> snapshotConsent = const Value.absent(),
                Value<String?> snapshotPhotoPath = const Value.absent(),
              }) => ExamStudentsCompanion(
                id: id,
                examId: examId,
                studentId: studentId,
                code: code,
                isSpare: isSpare,
                snapshotPin: snapshotPin,
                snapshotName: snapshotName,
                snapshotYear: snapshotYear,
                snapshotBranch: snapshotBranch,
                snapshotSection: snapshotSection,
                snapshotRoom: snapshotRoom,
                snapshotParentPhone: snapshotParentPhone,
                snapshotConsent: snapshotConsent,
                snapshotPhotoPath: snapshotPhotoPath,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int examId,
                Value<int?> studentId = const Value.absent(),
                required String code,
                Value<bool> isSpare = const Value.absent(),
                Value<String> snapshotPin = const Value.absent(),
                Value<String> snapshotName = const Value.absent(),
                Value<String> snapshotYear = const Value.absent(),
                Value<String> snapshotBranch = const Value.absent(),
                Value<String> snapshotSection = const Value.absent(),
                Value<String> snapshotRoom = const Value.absent(),
                Value<String> snapshotParentPhone = const Value.absent(),
                Value<bool> snapshotConsent = const Value.absent(),
                Value<String?> snapshotPhotoPath = const Value.absent(),
              }) => ExamStudentsCompanion.insert(
                id: id,
                examId: examId,
                studentId: studentId,
                code: code,
                isSpare: isSpare,
                snapshotPin: snapshotPin,
                snapshotName: snapshotName,
                snapshotYear: snapshotYear,
                snapshotBranch: snapshotBranch,
                snapshotSection: snapshotSection,
                snapshotRoom: snapshotRoom,
                snapshotParentPhone: snapshotParentPhone,
                snapshotConsent: snapshotConsent,
                snapshotPhotoPath: snapshotPhotoPath,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExamStudentsTable, ExamStudent>(table),
                  $$ExamStudentsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({
                examId = false,
                studentId = false,
                scansRefs = false,
                resultsRefs = false,
              }) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [
                    if (scansRefs) db.scans,
                    if (resultsRefs) db.results,
                  ],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (examId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.examId,
                                    referencedTable:
                                        $$ExamStudentsTableReferences
                                            ._examIdTable(db),
                                    referencedColumn:
                                        $$ExamStudentsTableReferences
                                            ._examIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }
                        if (studentId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.studentId,
                                    referencedTable:
                                        $$ExamStudentsTableReferences
                                            ._studentIdTable(db),
                                    referencedColumn:
                                        $$ExamStudentsTableReferences
                                            ._studentIdTable(db)
                                            .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (scansRefs)
                        await $_getPrefetchedDataByColumns<
                          ExamStudent,
                          $ExamStudentsTable,
                          Scan,
                          $ScansTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamStudentsTableReferences
                              ._scansRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamStudentsTableReferences(
                                db,
                                table,
                                p0,
                              ).scansRefs,
                          currentColumn: 'id',
                          referencedColumn: 'exam_student_id',
                          typedResults: items,
                        ),
                      if (resultsRefs)
                        await $_getPrefetchedDataByColumns<
                          ExamStudent,
                          $ExamStudentsTable,
                          Result,
                          $ResultsTable
                        >(
                          currentTable: table,
                          referencedTable: $$ExamStudentsTableReferences
                              ._resultsRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ExamStudentsTableReferences(
                                db,
                                table,
                                p0,
                              ).resultsRefs,
                          currentColumn: 'id',
                          referencedColumn: 'exam_student_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ExamStudentsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExamStudentsTable,
      ExamStudent,
      $$ExamStudentsTableFilterComposer,
      $$ExamStudentsTableOrderingComposer,
      $$ExamStudentsTableAnnotationComposer,
      $$ExamStudentsTableCreateCompanionBuilder,
      $$ExamStudentsTableUpdateCompanionBuilder,
      (ExamStudent, $$ExamStudentsTableReferences),
      ExamStudent,
      PrefetchHooks Function({
        bool examId,
        bool studentId,
        bool scansRefs,
        bool resultsRefs,
      })
    >;
typedef $$ScansTableCreateCompanionBuilder =
    ScansCompanion Function({
      Value<int> id,
      required int examId,
      Value<int?> examStudentId,
      required int page,
      Value<String?> setLabel,
      required String imagePath,
      Value<String?> originalImagePath,
      Value<double> sheetQuality,
      required String status,
      Value<DateTime> scannedAt,
    });
typedef $$ScansTableUpdateCompanionBuilder =
    ScansCompanion Function({
      Value<int> id,
      Value<int> examId,
      Value<int?> examStudentId,
      Value<int> page,
      Value<String?> setLabel,
      Value<String> imagePath,
      Value<String?> originalImagePath,
      Value<double> sheetQuality,
      Value<String> status,
      Value<DateTime> scannedAt,
    });

final class $$ScansTableReferences
    extends BaseReferences<_$AppDatabase, $ScansTable, Scan> {
  $$ScansTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamsTable _examIdTable(_$AppDatabase db) =>
      db.exams.createAlias('scans__exam_id__exams__id');

  $$ExamsTableProcessedTableManager get examId {
    final $_column = $_itemColumn<int>('exam_id')!;

    final manager = $$ExamsTableTableManager(
      $_db,
      $_db.exams,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_examIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static $ExamStudentsTable _examStudentIdTable(_$AppDatabase db) =>
      db.examStudents.createAlias('scans__exam_student_id__exam_students__id');

  $$ExamStudentsTableProcessedTableManager? get examStudentId {
    final $_column = $_itemColumn<int>('exam_student_id');
    if ($_column == null) return null;
    final manager = $$ExamStudentsTableTableManager(
      $_db,
      $_db.examStudents,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_examStudentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$AnswersTable, List<Answer>> _answersRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.answers,
    aliasName: 'scans__id__answers__scan_id',
  );

  $$AnswersTableProcessedTableManager get answersRefs {
    final manager = $$AnswersTableTableManager(
      $_db,
      $_db.answers,
    ).filter((f) => f.scanId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_answersRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ScansTableFilterComposer extends Composer<_$AppDatabase, $ScansTable> {
  $$ScansTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get setLabel => $composableBuilder(
    column: $table.setLabel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get imagePath => $composableBuilder(
    column: $table.imagePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get originalImagePath => $composableBuilder(
    column: $table.originalImagePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get sheetQuality => $composableBuilder(
    column: $table.sheetQuality,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get scannedAt => $composableBuilder(
    column: $table.scannedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ExamsTableFilterComposer get examId {
    final $$ExamsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableFilterComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ExamStudentsTableFilterComposer get examStudentId {
    final $$ExamStudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examStudentId,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableFilterComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> answersRefs(
    Expression<bool> Function($$AnswersTableFilterComposer f) f,
  ) {
    final $$AnswersTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.answers,
      getReferencedColumn: (t) => t.scanId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnswersTableFilterComposer(
            $db: $db,
            $table: $db.answers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ScansTableOrderingComposer
    extends Composer<_$AppDatabase, $ScansTable> {
  $$ScansTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get page => $composableBuilder(
    column: $table.page,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get setLabel => $composableBuilder(
    column: $table.setLabel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get imagePath => $composableBuilder(
    column: $table.imagePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get originalImagePath => $composableBuilder(
    column: $table.originalImagePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get sheetQuality => $composableBuilder(
    column: $table.sheetQuality,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get scannedAt => $composableBuilder(
    column: $table.scannedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExamsTableOrderingComposer get examId {
    final $$ExamsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableOrderingComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ExamStudentsTableOrderingComposer get examStudentId {
    final $$ExamStudentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examStudentId,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableOrderingComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ScansTableAnnotationComposer
    extends Composer<_$AppDatabase, $ScansTable> {
  $$ScansTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get page =>
      $composableBuilder(column: $table.page, builder: (column) => column);

  GeneratedColumn<String> get setLabel =>
      $composableBuilder(column: $table.setLabel, builder: (column) => column);

  GeneratedColumn<String> get imagePath =>
      $composableBuilder(column: $table.imagePath, builder: (column) => column);

  GeneratedColumn<String> get originalImagePath => $composableBuilder(
    column: $table.originalImagePath,
    builder: (column) => column,
  );

  GeneratedColumn<double> get sheetQuality => $composableBuilder(
    column: $table.sheetQuality,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get scannedAt =>
      $composableBuilder(column: $table.scannedAt, builder: (column) => column);

  $$ExamsTableAnnotationComposer get examId {
    final $$ExamsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examId,
      referencedTable: $db.exams,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamsTableAnnotationComposer(
            $db: $db,
            $table: $db.exams,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  $$ExamStudentsTableAnnotationComposer get examStudentId {
    final $$ExamStudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examStudentId,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> answersRefs<T extends Object>(
    Expression<T> Function($$AnswersTableAnnotationComposer a) f,
  ) {
    final $$AnswersTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.answers,
      getReferencedColumn: (t) => t.scanId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$AnswersTableAnnotationComposer(
            $db: $db,
            $table: $db.answers,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ScansTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ScansTable,
          Scan,
          $$ScansTableFilterComposer,
          $$ScansTableOrderingComposer,
          $$ScansTableAnnotationComposer,
          $$ScansTableCreateCompanionBuilder,
          $$ScansTableUpdateCompanionBuilder,
          (Scan, $$ScansTableReferences),
          Scan,
          PrefetchHooks Function({
            bool examId,
            bool examStudentId,
            bool answersRefs,
          })
        > {
  $$ScansTableTableManager(_$AppDatabase db, $ScansTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ScansTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ScansTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ScansTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> examId = const Value.absent(),
                Value<int?> examStudentId = const Value.absent(),
                Value<int> page = const Value.absent(),
                Value<String?> setLabel = const Value.absent(),
                Value<String> imagePath = const Value.absent(),
                Value<String?> originalImagePath = const Value.absent(),
                Value<double> sheetQuality = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> scannedAt = const Value.absent(),
              }) => ScansCompanion(
                id: id,
                examId: examId,
                examStudentId: examStudentId,
                page: page,
                setLabel: setLabel,
                imagePath: imagePath,
                originalImagePath: originalImagePath,
                sheetQuality: sheetQuality,
                status: status,
                scannedAt: scannedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int examId,
                Value<int?> examStudentId = const Value.absent(),
                required int page,
                Value<String?> setLabel = const Value.absent(),
                required String imagePath,
                Value<String?> originalImagePath = const Value.absent(),
                Value<double> sheetQuality = const Value.absent(),
                required String status,
                Value<DateTime> scannedAt = const Value.absent(),
              }) => ScansCompanion.insert(
                id: id,
                examId: examId,
                examStudentId: examStudentId,
                page: page,
                setLabel: setLabel,
                imagePath: imagePath,
                originalImagePath: originalImagePath,
                sheetQuality: sheetQuality,
                status: status,
                scannedAt: scannedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ScansTable, Scan>(table),
                  $$ScansTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({examId = false, examStudentId = false, answersRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [if (answersRefs) db.answers],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (examId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.examId,
                                    referencedTable: $$ScansTableReferences
                                        ._examIdTable(db),
                                    referencedColumn: $$ScansTableReferences
                                        ._examIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }
                        if (examStudentId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.examStudentId,
                                    referencedTable: $$ScansTableReferences
                                        ._examStudentIdTable(db),
                                    referencedColumn: $$ScansTableReferences
                                        ._examStudentIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (answersRefs)
                        await $_getPrefetchedDataByColumns<
                          Scan,
                          $ScansTable,
                          Answer,
                          $AnswersTable
                        >(
                          currentTable: table,
                          referencedTable: $$ScansTableReferences
                              ._answersRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ScansTableReferences(db, table, p0).answersRefs,
                          currentColumn: 'id',
                          referencedColumn: 'scan_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ScansTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ScansTable,
      Scan,
      $$ScansTableFilterComposer,
      $$ScansTableOrderingComposer,
      $$ScansTableAnnotationComposer,
      $$ScansTableCreateCompanionBuilder,
      $$ScansTableUpdateCompanionBuilder,
      (Scan, $$ScansTableReferences),
      Scan,
      PrefetchHooks Function({
        bool examId,
        bool examStudentId,
        bool answersRefs,
      })
    >;
typedef $$AnswersTableCreateCompanionBuilder =
    AnswersCompanion Function({
      Value<int> id,
      required int scanId,
      required int question,
      required String detectedOptions,
      required String finalOptions,
      required String fillScores,
      Value<String> status,
      Value<double> confidence,
      Value<bool> reviewed,
      Value<String> flag,
    });
typedef $$AnswersTableUpdateCompanionBuilder =
    AnswersCompanion Function({
      Value<int> id,
      Value<int> scanId,
      Value<int> question,
      Value<String> detectedOptions,
      Value<String> finalOptions,
      Value<String> fillScores,
      Value<String> status,
      Value<double> confidence,
      Value<bool> reviewed,
      Value<String> flag,
    });

final class $$AnswersTableReferences
    extends BaseReferences<_$AppDatabase, $AnswersTable, Answer> {
  $$AnswersTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ScansTable _scanIdTable(_$AppDatabase db) =>
      db.scans.createAlias('answers__scan_id__scans__id');

  $$ScansTableProcessedTableManager get scanId {
    final $_column = $_itemColumn<int>('scan_id')!;

    final manager = $$ScansTableTableManager(
      $_db,
      $_db.scans,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_scanIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$AnswersTableFilterComposer
    extends Composer<_$AppDatabase, $AnswersTable> {
  $$AnswersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get question => $composableBuilder(
    column: $table.question,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get detectedOptions => $composableBuilder(
    column: $table.detectedOptions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get finalOptions => $composableBuilder(
    column: $table.finalOptions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get fillScores => $composableBuilder(
    column: $table.fillScores,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get reviewed => $composableBuilder(
    column: $table.reviewed,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get flag => $composableBuilder(
    column: $table.flag,
    builder: (column) => ColumnFilters(column),
  );

  $$ScansTableFilterComposer get scanId {
    final $$ScansTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scanId,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableFilterComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnswersTableOrderingComposer
    extends Composer<_$AppDatabase, $AnswersTable> {
  $$AnswersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get question => $composableBuilder(
    column: $table.question,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get detectedOptions => $composableBuilder(
    column: $table.detectedOptions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get finalOptions => $composableBuilder(
    column: $table.finalOptions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get fillScores => $composableBuilder(
    column: $table.fillScores,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get reviewed => $composableBuilder(
    column: $table.reviewed,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get flag => $composableBuilder(
    column: $table.flag,
    builder: (column) => ColumnOrderings(column),
  );

  $$ScansTableOrderingComposer get scanId {
    final $$ScansTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scanId,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableOrderingComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnswersTableAnnotationComposer
    extends Composer<_$AppDatabase, $AnswersTable> {
  $$AnswersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get question =>
      $composableBuilder(column: $table.question, builder: (column) => column);

  GeneratedColumn<String> get detectedOptions => $composableBuilder(
    column: $table.detectedOptions,
    builder: (column) => column,
  );

  GeneratedColumn<String> get finalOptions => $composableBuilder(
    column: $table.finalOptions,
    builder: (column) => column,
  );

  GeneratedColumn<String> get fillScores => $composableBuilder(
    column: $table.fillScores,
    builder: (column) => column,
  );

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<double> get confidence => $composableBuilder(
    column: $table.confidence,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get reviewed =>
      $composableBuilder(column: $table.reviewed, builder: (column) => column);

  GeneratedColumn<String> get flag =>
      $composableBuilder(column: $table.flag, builder: (column) => column);

  $$ScansTableAnnotationComposer get scanId {
    final $$ScansTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.scanId,
      referencedTable: $db.scans,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ScansTableAnnotationComposer(
            $db: $db,
            $table: $db.scans,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$AnswersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AnswersTable,
          Answer,
          $$AnswersTableFilterComposer,
          $$AnswersTableOrderingComposer,
          $$AnswersTableAnnotationComposer,
          $$AnswersTableCreateCompanionBuilder,
          $$AnswersTableUpdateCompanionBuilder,
          (Answer, $$AnswersTableReferences),
          Answer,
          PrefetchHooks Function({bool scanId})
        > {
  $$AnswersTableTableManager(_$AppDatabase db, $AnswersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AnswersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AnswersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AnswersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> scanId = const Value.absent(),
                Value<int> question = const Value.absent(),
                Value<String> detectedOptions = const Value.absent(),
                Value<String> finalOptions = const Value.absent(),
                Value<String> fillScores = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<double> confidence = const Value.absent(),
                Value<bool> reviewed = const Value.absent(),
                Value<String> flag = const Value.absent(),
              }) => AnswersCompanion(
                id: id,
                scanId: scanId,
                question: question,
                detectedOptions: detectedOptions,
                finalOptions: finalOptions,
                fillScores: fillScores,
                status: status,
                confidence: confidence,
                reviewed: reviewed,
                flag: flag,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int scanId,
                required int question,
                required String detectedOptions,
                required String finalOptions,
                required String fillScores,
                Value<String> status = const Value.absent(),
                Value<double> confidence = const Value.absent(),
                Value<bool> reviewed = const Value.absent(),
                Value<String> flag = const Value.absent(),
              }) => AnswersCompanion.insert(
                id: id,
                scanId: scanId,
                question: question,
                detectedOptions: detectedOptions,
                finalOptions: finalOptions,
                fillScores: fillScores,
                status: status,
                confidence: confidence,
                reviewed: reviewed,
                flag: flag,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$AnswersTable, Answer>(table),
                  $$AnswersTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({scanId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (scanId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.scanId,
                                referencedTable: $$AnswersTableReferences
                                    ._scanIdTable(db),
                                referencedColumn: $$AnswersTableReferences
                                    ._scanIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$AnswersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AnswersTable,
      Answer,
      $$AnswersTableFilterComposer,
      $$AnswersTableOrderingComposer,
      $$AnswersTableAnnotationComposer,
      $$AnswersTableCreateCompanionBuilder,
      $$AnswersTableUpdateCompanionBuilder,
      (Answer, $$AnswersTableReferences),
      Answer,
      PrefetchHooks Function({bool scanId})
    >;
typedef $$ResultsTableCreateCompanionBuilder =
    ResultsCompanion Function({
      Value<int> id,
      required int examStudentId,
      required int correct,
      required int wrong,
      required int blank,
      Value<int> cancelled,
      required int score,
      required int maxScore,
      Value<DateTime?> approvedAt,
    });
typedef $$ResultsTableUpdateCompanionBuilder =
    ResultsCompanion Function({
      Value<int> id,
      Value<int> examStudentId,
      Value<int> correct,
      Value<int> wrong,
      Value<int> blank,
      Value<int> cancelled,
      Value<int> score,
      Value<int> maxScore,
      Value<DateTime?> approvedAt,
    });

final class $$ResultsTableReferences
    extends BaseReferences<_$AppDatabase, $ResultsTable, Result> {
  $$ResultsTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ExamStudentsTable _examStudentIdTable(_$AppDatabase db) => db
      .examStudents
      .createAlias('results__exam_student_id__exam_students__id');

  $$ExamStudentsTableProcessedTableManager get examStudentId {
    final $_column = $_itemColumn<int>('exam_student_id')!;

    final manager = $$ExamStudentsTableTableManager(
      $_db,
      $_db.examStudents,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_examStudentIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }

  static MultiTypedResultKey<$MessagesTable, List<Message>> _messagesRefsTable(
    _$AppDatabase db,
  ) => MultiTypedResultKey.fromTable(
    db.messages,
    aliasName: 'results__id__messages__result_id',
  );

  $$MessagesTableProcessedTableManager get messagesRefs {
    final manager = $$MessagesTableTableManager(
      $_db,
      $_db.messages,
    ).filter((f) => f.resultId.id.sqlEquals($_itemColumn<int>('id')!));

    final cache = $_typedResult.readTableOrNull(_messagesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ResultsTableFilterComposer
    extends Composer<_$AppDatabase, $ResultsTable> {
  $$ResultsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get correct => $composableBuilder(
    column: $table.correct,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get wrong => $composableBuilder(
    column: $table.wrong,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get blank => $composableBuilder(
    column: $table.blank,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cancelled => $composableBuilder(
    column: $table.cancelled,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get score => $composableBuilder(
    column: $table.score,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get maxScore => $composableBuilder(
    column: $table.maxScore,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get approvedAt => $composableBuilder(
    column: $table.approvedAt,
    builder: (column) => ColumnFilters(column),
  );

  $$ExamStudentsTableFilterComposer get examStudentId {
    final $$ExamStudentsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examStudentId,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableFilterComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<bool> messagesRefs(
    Expression<bool> Function($$MessagesTableFilterComposer f) f,
  ) {
    final $$MessagesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messages,
      getReferencedColumn: (t) => t.resultId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessagesTableFilterComposer(
            $db: $db,
            $table: $db.messages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ResultsTableOrderingComposer
    extends Composer<_$AppDatabase, $ResultsTable> {
  $$ResultsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get correct => $composableBuilder(
    column: $table.correct,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get wrong => $composableBuilder(
    column: $table.wrong,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get blank => $composableBuilder(
    column: $table.blank,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cancelled => $composableBuilder(
    column: $table.cancelled,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get score => $composableBuilder(
    column: $table.score,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get maxScore => $composableBuilder(
    column: $table.maxScore,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get approvedAt => $composableBuilder(
    column: $table.approvedAt,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExamStudentsTableOrderingComposer get examStudentId {
    final $$ExamStudentsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examStudentId,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableOrderingComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$ResultsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ResultsTable> {
  $$ResultsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<int> get correct =>
      $composableBuilder(column: $table.correct, builder: (column) => column);

  GeneratedColumn<int> get wrong =>
      $composableBuilder(column: $table.wrong, builder: (column) => column);

  GeneratedColumn<int> get blank =>
      $composableBuilder(column: $table.blank, builder: (column) => column);

  GeneratedColumn<int> get cancelled =>
      $composableBuilder(column: $table.cancelled, builder: (column) => column);

  GeneratedColumn<int> get score =>
      $composableBuilder(column: $table.score, builder: (column) => column);

  GeneratedColumn<int> get maxScore =>
      $composableBuilder(column: $table.maxScore, builder: (column) => column);

  GeneratedColumn<DateTime> get approvedAt => $composableBuilder(
    column: $table.approvedAt,
    builder: (column) => column,
  );

  $$ExamStudentsTableAnnotationComposer get examStudentId {
    final $$ExamStudentsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.examStudentId,
      referencedTable: $db.examStudents,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExamStudentsTableAnnotationComposer(
            $db: $db,
            $table: $db.examStudents,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }

  Expression<T> messagesRefs<T extends Object>(
    Expression<T> Function($$MessagesTableAnnotationComposer a) f,
  ) {
    final $$MessagesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.messages,
      getReferencedColumn: (t) => t.resultId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$MessagesTableAnnotationComposer(
            $db: $db,
            $table: $db.messages,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ResultsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ResultsTable,
          Result,
          $$ResultsTableFilterComposer,
          $$ResultsTableOrderingComposer,
          $$ResultsTableAnnotationComposer,
          $$ResultsTableCreateCompanionBuilder,
          $$ResultsTableUpdateCompanionBuilder,
          (Result, $$ResultsTableReferences),
          Result,
          PrefetchHooks Function({bool examStudentId, bool messagesRefs})
        > {
  $$ResultsTableTableManager(_$AppDatabase db, $ResultsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ResultsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ResultsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ResultsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> examStudentId = const Value.absent(),
                Value<int> correct = const Value.absent(),
                Value<int> wrong = const Value.absent(),
                Value<int> blank = const Value.absent(),
                Value<int> cancelled = const Value.absent(),
                Value<int> score = const Value.absent(),
                Value<int> maxScore = const Value.absent(),
                Value<DateTime?> approvedAt = const Value.absent(),
              }) => ResultsCompanion(
                id: id,
                examStudentId: examStudentId,
                correct: correct,
                wrong: wrong,
                blank: blank,
                cancelled: cancelled,
                score: score,
                maxScore: maxScore,
                approvedAt: approvedAt,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int examStudentId,
                required int correct,
                required int wrong,
                required int blank,
                Value<int> cancelled = const Value.absent(),
                required int score,
                required int maxScore,
                Value<DateTime?> approvedAt = const Value.absent(),
              }) => ResultsCompanion.insert(
                id: id,
                examStudentId: examStudentId,
                correct: correct,
                wrong: wrong,
                blank: blank,
                cancelled: cancelled,
                score: score,
                maxScore: maxScore,
                approvedAt: approvedAt,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ResultsTable, Result>(table),
                  $$ResultsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback:
              ({examStudentId = false, messagesRefs = false}) {
                return PrefetchHooks(
                  db: db,
                  explicitlyWatchedTables: [if (messagesRefs) db.messages],
                  addJoins:
                      <
                        T extends TableManagerState<
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic,
                          dynamic
                        >
                      >(state) {
                        if (examStudentId) {
                          state =
                              state.withJoin(
                                    currentTable: table,
                                    currentColumn: table.examStudentId,
                                    referencedTable: $$ResultsTableReferences
                                        ._examStudentIdTable(db),
                                    referencedColumn: $$ResultsTableReferences
                                        ._examStudentIdTable(db)
                                        .id,
                                  )
                                  as T;
                        }

                        return state;
                      },
                  getPrefetchedDataCallback: (items) async {
                    return [
                      if (messagesRefs)
                        await $_getPrefetchedDataByColumns<
                          Result,
                          $ResultsTable,
                          Message,
                          $MessagesTable
                        >(
                          currentTable: table,
                          referencedTable: $$ResultsTableReferences
                              ._messagesRefsTable(db),
                          managerFromTypedResult: (p0) =>
                              $$ResultsTableReferences(
                                db,
                                table,
                                p0,
                              ).messagesRefs,
                          currentColumn: 'id',
                          referencedColumn: 'result_id',
                          typedResults: items,
                        ),
                    ];
                  },
                );
              },
        ),
      );
}

typedef $$ResultsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ResultsTable,
      Result,
      $$ResultsTableFilterComposer,
      $$ResultsTableOrderingComposer,
      $$ResultsTableAnnotationComposer,
      $$ResultsTableCreateCompanionBuilder,
      $$ResultsTableUpdateCompanionBuilder,
      (Result, $$ResultsTableReferences),
      Result,
      PrefetchHooks Function({bool examStudentId, bool messagesRefs})
    >;
typedef $$MessagesTableCreateCompanionBuilder =
    MessagesCompanion Function({
      Value<int> id,
      required int resultId,
      Value<String> channel,
      Value<String> status,
      Value<DateTime> updatedAt,
      Value<String?> error,
    });
typedef $$MessagesTableUpdateCompanionBuilder =
    MessagesCompanion Function({
      Value<int> id,
      Value<int> resultId,
      Value<String> channel,
      Value<String> status,
      Value<DateTime> updatedAt,
      Value<String?> error,
    });

final class $$MessagesTableReferences
    extends BaseReferences<_$AppDatabase, $MessagesTable, Message> {
  $$MessagesTableReferences(super.$_db, super.$_table, super.$_typedResult);

  static $ResultsTable _resultIdTable(_$AppDatabase db) =>
      db.results.createAlias('messages__result_id__results__id');

  $$ResultsTableProcessedTableManager get resultId {
    final $_column = $_itemColumn<int>('result_id')!;

    final manager = $$ResultsTableTableManager(
      $_db,
      $_db.results,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_resultIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$MessagesTableFilterComposer
    extends Composer<_$AppDatabase, $MessagesTable> {
  $$MessagesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnFilters(column),
  );

  $$ResultsTableFilterComposer get resultId {
    final $$ResultsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.resultId,
      referencedTable: $db.results,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ResultsTableFilterComposer(
            $db: $db,
            $table: $db.results,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessagesTableOrderingComposer
    extends Composer<_$AppDatabase, $MessagesTable> {
  $$MessagesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get channel => $composableBuilder(
    column: $table.channel,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get error => $composableBuilder(
    column: $table.error,
    builder: (column) => ColumnOrderings(column),
  );

  $$ResultsTableOrderingComposer get resultId {
    final $$ResultsTableOrderingComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.resultId,
      referencedTable: $db.results,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ResultsTableOrderingComposer(
            $db: $db,
            $table: $db.results,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessagesTableAnnotationComposer
    extends Composer<_$AppDatabase, $MessagesTable> {
  $$MessagesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get channel =>
      $composableBuilder(column: $table.channel, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<String> get error =>
      $composableBuilder(column: $table.error, builder: (column) => column);

  $$ResultsTableAnnotationComposer get resultId {
    final $$ResultsTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.resultId,
      referencedTable: $db.results,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ResultsTableAnnotationComposer(
            $db: $db,
            $table: $db.results,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$MessagesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $MessagesTable,
          Message,
          $$MessagesTableFilterComposer,
          $$MessagesTableOrderingComposer,
          $$MessagesTableAnnotationComposer,
          $$MessagesTableCreateCompanionBuilder,
          $$MessagesTableUpdateCompanionBuilder,
          (Message, $$MessagesTableReferences),
          Message,
          PrefetchHooks Function({bool resultId})
        > {
  $$MessagesTableTableManager(_$AppDatabase db, $MessagesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$MessagesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$MessagesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$MessagesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<int> resultId = const Value.absent(),
                Value<String> channel = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String?> error = const Value.absent(),
              }) => MessagesCompanion(
                id: id,
                resultId: resultId,
                channel: channel,
                status: status,
                updatedAt: updatedAt,
                error: error,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                required int resultId,
                Value<String> channel = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime> updatedAt = const Value.absent(),
                Value<String?> error = const Value.absent(),
              }) => MessagesCompanion.insert(
                id: id,
                resultId: resultId,
                channel: channel,
                status: status,
                updatedAt: updatedAt,
                error: error,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$MessagesTable, Message>(table),
                  $$MessagesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({resultId = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [],
              addJoins:
                  <
                    T extends TableManagerState<
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic,
                      dynamic
                    >
                  >(state) {
                    if (resultId) {
                      state =
                          state.withJoin(
                                currentTable: table,
                                currentColumn: table.resultId,
                                referencedTable: $$MessagesTableReferences
                                    ._resultIdTable(db),
                                referencedColumn: $$MessagesTableReferences
                                    ._resultIdTable(db)
                                    .id,
                              )
                              as T;
                    }

                    return state;
                  },
              getPrefetchedDataCallback: (items) async {
                return [];
              },
            );
          },
        ),
      );
}

typedef $$MessagesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $MessagesTable,
      Message,
      $$MessagesTableFilterComposer,
      $$MessagesTableOrderingComposer,
      $$MessagesTableAnnotationComposer,
      $$MessagesTableCreateCompanionBuilder,
      $$MessagesTableUpdateCompanionBuilder,
      (Message, $$MessagesTableReferences),
      Message,
      PrefetchHooks Function({bool resultId})
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$CollegesTableTableManager get colleges =>
      $$CollegesTableTableManager(_db, _db.colleges);
  $$StudentsTableTableManager get students =>
      $$StudentsTableTableManager(_db, _db.students);
  $$ExamsTableTableManager get exams =>
      $$ExamsTableTableManager(_db, _db.exams);
  $$ExamSectionsTableTableManager get examSections =>
      $$ExamSectionsTableTableManager(_db, _db.examSections);
  $$AnswerKeysTableTableManager get answerKeys =>
      $$AnswerKeysTableTableManager(_db, _db.answerKeys);
  $$ExamStudentsTableTableManager get examStudents =>
      $$ExamStudentsTableTableManager(_db, _db.examStudents);
  $$ScansTableTableManager get scans =>
      $$ScansTableTableManager(_db, _db.scans);
  $$AnswersTableTableManager get answers =>
      $$AnswersTableTableManager(_db, _db.answers);
  $$ResultsTableTableManager get results =>
      $$ResultsTableTableManager(_db, _db.results);
  $$MessagesTableTableManager get messages =>
      $$MessagesTableTableManager(_db, _db.messages);
}
