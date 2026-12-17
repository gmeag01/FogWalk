// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $VisitedCellsTable extends VisitedCells
    with TableInfo<$VisitedCellsTable, VisitedCell> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VisitedCellsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cellIdMeta = const VerificationMeta('cellId');
  @override
  late final GeneratedColumn<int> cellId = GeneratedColumn<int>(
    'cell_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstAtMeta = const VerificationMeta(
    'firstAt',
  );
  @override
  late final GeneratedColumn<int> firstAt = GeneratedColumn<int>(
    'first_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('REAL'),
  );
  static const VerificationMeta _dongCodeMeta = const VerificationMeta(
    'dongCode',
  );
  @override
  late final GeneratedColumn<String> dongCode = GeneratedColumn<String>(
    'dong_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _reachableMeta = const VerificationMeta(
    'reachable',
  );
  @override
  late final GeneratedColumn<bool> reachable = GeneratedColumn<bool>(
    'reachable',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("reachable" IN (0, 1))',
    ),
    defaultValue: const Constant(true),
  );
  static const VerificationMeta _centerLatMeta = const VerificationMeta(
    'centerLat',
  );
  @override
  late final GeneratedColumn<double> centerLat = GeneratedColumn<double>(
    'center_lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _centerLngMeta = const VerificationMeta(
    'centerLng',
  );
  @override
  late final GeneratedColumn<double> centerLng = GeneratedColumn<double>(
    'center_lng',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    cellId,
    firstAt,
    source,
    dongCode,
    reachable,
    centerLat,
    centerLng,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'visited_cell';
  @override
  VerificationContext validateIntegrity(
    Insertable<VisitedCell> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cell_id')) {
      context.handle(
        _cellIdMeta,
        cellId.isAcceptableOrUnknown(data['cell_id']!, _cellIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cellIdMeta);
    }
    if (data.containsKey('first_at')) {
      context.handle(
        _firstAtMeta,
        firstAt.isAcceptableOrUnknown(data['first_at']!, _firstAtMeta),
      );
    } else if (isInserting) {
      context.missing(_firstAtMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('dong_code')) {
      context.handle(
        _dongCodeMeta,
        dongCode.isAcceptableOrUnknown(data['dong_code']!, _dongCodeMeta),
      );
    }
    if (data.containsKey('reachable')) {
      context.handle(
        _reachableMeta,
        reachable.isAcceptableOrUnknown(data['reachable']!, _reachableMeta),
      );
    }
    if (data.containsKey('center_lat')) {
      context.handle(
        _centerLatMeta,
        centerLat.isAcceptableOrUnknown(data['center_lat']!, _centerLatMeta),
      );
    } else if (isInserting) {
      context.missing(_centerLatMeta);
    }
    if (data.containsKey('center_lng')) {
      context.handle(
        _centerLngMeta,
        centerLng.isAcceptableOrUnknown(data['center_lng']!, _centerLngMeta),
      );
    } else if (isInserting) {
      context.missing(_centerLngMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cellId, source};
  @override
  VisitedCell map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VisitedCell(
      cellId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cell_id'],
      )!,
      firstAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}first_at'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      dongCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dong_code'],
      ),
      reachable: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}reachable'],
      )!,
      centerLat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}center_lat'],
      )!,
      centerLng: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}center_lng'],
      )!,
    );
  }

  @override
  $VisitedCellsTable createAlias(String alias) {
    return $VisitedCellsTable(attachedDatabase, alias);
  }
}

class VisitedCell extends DataClass implements Insertable<VisitedCell> {
  final int cellId;
  final int firstAt;
  final String source;
  final String? dongCode;
  final bool reachable;
  final double centerLat;
  final double centerLng;
  const VisitedCell({
    required this.cellId,
    required this.firstAt,
    required this.source,
    this.dongCode,
    required this.reachable,
    required this.centerLat,
    required this.centerLng,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cell_id'] = Variable<int>(cellId);
    map['first_at'] = Variable<int>(firstAt);
    map['source'] = Variable<String>(source);
    if (!nullToAbsent || dongCode != null) {
      map['dong_code'] = Variable<String>(dongCode);
    }
    map['reachable'] = Variable<bool>(reachable);
    map['center_lat'] = Variable<double>(centerLat);
    map['center_lng'] = Variable<double>(centerLng);
    return map;
  }

  VisitedCellsCompanion toCompanion(bool nullToAbsent) {
    return VisitedCellsCompanion(
      cellId: Value(cellId),
      firstAt: Value(firstAt),
      source: Value(source),
      dongCode: dongCode == null && nullToAbsent
          ? const Value.absent()
          : Value(dongCode),
      reachable: Value(reachable),
      centerLat: Value(centerLat),
      centerLng: Value(centerLng),
    );
  }

  factory VisitedCell.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VisitedCell(
      cellId: serializer.fromJson<int>(json['cellId']),
      firstAt: serializer.fromJson<int>(json['firstAt']),
      source: serializer.fromJson<String>(json['source']),
      dongCode: serializer.fromJson<String?>(json['dongCode']),
      reachable: serializer.fromJson<bool>(json['reachable']),
      centerLat: serializer.fromJson<double>(json['centerLat']),
      centerLng: serializer.fromJson<double>(json['centerLng']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cellId': serializer.toJson<int>(cellId),
      'firstAt': serializer.toJson<int>(firstAt),
      'source': serializer.toJson<String>(source),
      'dongCode': serializer.toJson<String?>(dongCode),
      'reachable': serializer.toJson<bool>(reachable),
      'centerLat': serializer.toJson<double>(centerLat),
      'centerLng': serializer.toJson<double>(centerLng),
    };
  }

  VisitedCell copyWith({
    int? cellId,
    int? firstAt,
    String? source,
    Value<String?> dongCode = const Value.absent(),
    bool? reachable,
    double? centerLat,
    double? centerLng,
  }) => VisitedCell(
    cellId: cellId ?? this.cellId,
    firstAt: firstAt ?? this.firstAt,
    source: source ?? this.source,
    dongCode: dongCode.present ? dongCode.value : this.dongCode,
    reachable: reachable ?? this.reachable,
    centerLat: centerLat ?? this.centerLat,
    centerLng: centerLng ?? this.centerLng,
  );
  VisitedCell copyWithCompanion(VisitedCellsCompanion data) {
    return VisitedCell(
      cellId: data.cellId.present ? data.cellId.value : this.cellId,
      firstAt: data.firstAt.present ? data.firstAt.value : this.firstAt,
      source: data.source.present ? data.source.value : this.source,
      dongCode: data.dongCode.present ? data.dongCode.value : this.dongCode,
      reachable: data.reachable.present ? data.reachable.value : this.reachable,
      centerLat: data.centerLat.present ? data.centerLat.value : this.centerLat,
      centerLng: data.centerLng.present ? data.centerLng.value : this.centerLng,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VisitedCell(')
          ..write('cellId: $cellId, ')
          ..write('firstAt: $firstAt, ')
          ..write('source: $source, ')
          ..write('dongCode: $dongCode, ')
          ..write('reachable: $reachable, ')
          ..write('centerLat: $centerLat, ')
          ..write('centerLng: $centerLng')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    cellId,
    firstAt,
    source,
    dongCode,
    reachable,
    centerLat,
    centerLng,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VisitedCell &&
          other.cellId == this.cellId &&
          other.firstAt == this.firstAt &&
          other.source == this.source &&
          other.dongCode == this.dongCode &&
          other.reachable == this.reachable &&
          other.centerLat == this.centerLat &&
          other.centerLng == this.centerLng);
}

class VisitedCellsCompanion extends UpdateCompanion<VisitedCell> {
  final Value<int> cellId;
  final Value<int> firstAt;
  final Value<String> source;
  final Value<String?> dongCode;
  final Value<bool> reachable;
  final Value<double> centerLat;
  final Value<double> centerLng;
  final Value<int> rowid;
  const VisitedCellsCompanion({
    this.cellId = const Value.absent(),
    this.firstAt = const Value.absent(),
    this.source = const Value.absent(),
    this.dongCode = const Value.absent(),
    this.reachable = const Value.absent(),
    this.centerLat = const Value.absent(),
    this.centerLng = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VisitedCellsCompanion.insert({
    required int cellId,
    required int firstAt,
    this.source = const Value.absent(),
    this.dongCode = const Value.absent(),
    this.reachable = const Value.absent(),
    required double centerLat,
    required double centerLng,
    this.rowid = const Value.absent(),
  }) : cellId = Value(cellId),
       firstAt = Value(firstAt),
       centerLat = Value(centerLat),
       centerLng = Value(centerLng);
  static Insertable<VisitedCell> custom({
    Expression<int>? cellId,
    Expression<int>? firstAt,
    Expression<String>? source,
    Expression<String>? dongCode,
    Expression<bool>? reachable,
    Expression<double>? centerLat,
    Expression<double>? centerLng,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cellId != null) 'cell_id': cellId,
      if (firstAt != null) 'first_at': firstAt,
      if (source != null) 'source': source,
      if (dongCode != null) 'dong_code': dongCode,
      if (reachable != null) 'reachable': reachable,
      if (centerLat != null) 'center_lat': centerLat,
      if (centerLng != null) 'center_lng': centerLng,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VisitedCellsCompanion copyWith({
    Value<int>? cellId,
    Value<int>? firstAt,
    Value<String>? source,
    Value<String?>? dongCode,
    Value<bool>? reachable,
    Value<double>? centerLat,
    Value<double>? centerLng,
    Value<int>? rowid,
  }) {
    return VisitedCellsCompanion(
      cellId: cellId ?? this.cellId,
      firstAt: firstAt ?? this.firstAt,
      source: source ?? this.source,
      dongCode: dongCode ?? this.dongCode,
      reachable: reachable ?? this.reachable,
      centerLat: centerLat ?? this.centerLat,
      centerLng: centerLng ?? this.centerLng,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cellId.present) {
      map['cell_id'] = Variable<int>(cellId.value);
    }
    if (firstAt.present) {
      map['first_at'] = Variable<int>(firstAt.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (dongCode.present) {
      map['dong_code'] = Variable<String>(dongCode.value);
    }
    if (reachable.present) {
      map['reachable'] = Variable<bool>(reachable.value);
    }
    if (centerLat.present) {
      map['center_lat'] = Variable<double>(centerLat.value);
    }
    if (centerLng.present) {
      map['center_lng'] = Variable<double>(centerLng.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VisitedCellsCompanion(')
          ..write('cellId: $cellId, ')
          ..write('firstAt: $firstAt, ')
          ..write('source: $source, ')
          ..write('dongCode: $dongCode, ')
          ..write('reachable: $reachable, ')
          ..write('centerLat: $centerLat, ')
          ..write('centerLng: $centerLng, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PassedCellsTable extends PassedCells
    with TableInfo<$PassedCellsTable, PassedCell> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PassedCellsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _cellIdMeta = const VerificationMeta('cellId');
  @override
  late final GeneratedColumn<int> cellId = GeneratedColumn<int>(
    'cell_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _firstAtMeta = const VerificationMeta(
    'firstAt',
  );
  @override
  late final GeneratedColumn<int> firstAt = GeneratedColumn<int>(
    'first_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('REAL'),
  );
  @override
  List<GeneratedColumn> get $columns => [cellId, firstAt, source];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'passed_cell';
  @override
  VerificationContext validateIntegrity(
    Insertable<PassedCell> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('cell_id')) {
      context.handle(
        _cellIdMeta,
        cellId.isAcceptableOrUnknown(data['cell_id']!, _cellIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cellIdMeta);
    }
    if (data.containsKey('first_at')) {
      context.handle(
        _firstAtMeta,
        firstAt.isAcceptableOrUnknown(data['first_at']!, _firstAtMeta),
      );
    } else if (isInserting) {
      context.missing(_firstAtMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {cellId, source};
  @override
  PassedCell map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return PassedCell(
      cellId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cell_id'],
      )!,
      firstAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}first_at'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
    );
  }

  @override
  $PassedCellsTable createAlias(String alias) {
    return $PassedCellsTable(attachedDatabase, alias);
  }
}

class PassedCell extends DataClass implements Insertable<PassedCell> {
  final int cellId;
  final int firstAt;
  final String source;
  const PassedCell({
    required this.cellId,
    required this.firstAt,
    required this.source,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['cell_id'] = Variable<int>(cellId);
    map['first_at'] = Variable<int>(firstAt);
    map['source'] = Variable<String>(source);
    return map;
  }

  PassedCellsCompanion toCompanion(bool nullToAbsent) {
    return PassedCellsCompanion(
      cellId: Value(cellId),
      firstAt: Value(firstAt),
      source: Value(source),
    );
  }

  factory PassedCell.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return PassedCell(
      cellId: serializer.fromJson<int>(json['cellId']),
      firstAt: serializer.fromJson<int>(json['firstAt']),
      source: serializer.fromJson<String>(json['source']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'cellId': serializer.toJson<int>(cellId),
      'firstAt': serializer.toJson<int>(firstAt),
      'source': serializer.toJson<String>(source),
    };
  }

  PassedCell copyWith({int? cellId, int? firstAt, String? source}) =>
      PassedCell(
        cellId: cellId ?? this.cellId,
        firstAt: firstAt ?? this.firstAt,
        source: source ?? this.source,
      );
  PassedCell copyWithCompanion(PassedCellsCompanion data) {
    return PassedCell(
      cellId: data.cellId.present ? data.cellId.value : this.cellId,
      firstAt: data.firstAt.present ? data.firstAt.value : this.firstAt,
      source: data.source.present ? data.source.value : this.source,
    );
  }

  @override
  String toString() {
    return (StringBuffer('PassedCell(')
          ..write('cellId: $cellId, ')
          ..write('firstAt: $firstAt, ')
          ..write('source: $source')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(cellId, firstAt, source);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is PassedCell &&
          other.cellId == this.cellId &&
          other.firstAt == this.firstAt &&
          other.source == this.source);
}

class PassedCellsCompanion extends UpdateCompanion<PassedCell> {
  final Value<int> cellId;
  final Value<int> firstAt;
  final Value<String> source;
  final Value<int> rowid;
  const PassedCellsCompanion({
    this.cellId = const Value.absent(),
    this.firstAt = const Value.absent(),
    this.source = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PassedCellsCompanion.insert({
    required int cellId,
    required int firstAt,
    this.source = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : cellId = Value(cellId),
       firstAt = Value(firstAt);
  static Insertable<PassedCell> custom({
    Expression<int>? cellId,
    Expression<int>? firstAt,
    Expression<String>? source,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (cellId != null) 'cell_id': cellId,
      if (firstAt != null) 'first_at': firstAt,
      if (source != null) 'source': source,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PassedCellsCompanion copyWith({
    Value<int>? cellId,
    Value<int>? firstAt,
    Value<String>? source,
    Value<int>? rowid,
  }) {
    return PassedCellsCompanion(
      cellId: cellId ?? this.cellId,
      firstAt: firstAt ?? this.firstAt,
      source: source ?? this.source,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (cellId.present) {
      map['cell_id'] = Variable<int>(cellId.value);
    }
    if (firstAt.present) {
      map['first_at'] = Variable<int>(firstAt.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PassedCellsCompanion(')
          ..write('cellId: $cellId, ')
          ..write('firstAt: $firstAt, ')
          ..write('source: $source, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $PinsTable extends Pins with TableInfo<$PinsTable, Pin> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $PinsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('REAL'),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<int> createdAt = GeneratedColumn<int>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _deletedMeta = const VerificationMeta(
    'deleted',
  );
  @override
  late final GeneratedColumn<bool> deleted = GeneratedColumn<bool>(
    'deleted',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("deleted" IN (0, 1))',
    ),
    defaultValue: const Constant(false),
  );
  static const VerificationMeta _pickMethodMeta = const VerificationMeta(
    'pickMethod',
  );
  @override
  late final GeneratedColumn<String> pickMethod = GeneratedColumn<String>(
    'pick_method',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lngMeta = const VerificationMeta('lng');
  @override
  late final GeneratedColumn<double> lng = GeneratedColumn<double>(
    'lng',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accuracyMMeta = const VerificationMeta(
    'accuracyM',
  );
  @override
  late final GeneratedColumn<double> accuracyM = GeneratedColumn<double>(
    'accuracy_m',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _fixedAtMeta = const VerificationMeta(
    'fixedAt',
  );
  @override
  late final GeneratedColumn<int> fixedAt = GeneratedColumn<int>(
    'fixed_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _adjustedMeta = const VerificationMeta(
    'adjusted',
  );
  @override
  late final GeneratedColumn<bool> adjusted = GeneratedColumn<bool>(
    'adjusted',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("adjusted" IN (0, 1))',
    ),
  );
  static const VerificationMeta _placeNameMeta = const VerificationMeta(
    'placeName',
  );
  @override
  late final GeneratedColumn<String> placeName = GeneratedColumn<String>(
    'place_name',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _cellIdMeta = const VerificationMeta('cellId');
  @override
  late final GeneratedColumn<int> cellId = GeneratedColumn<int>(
    'cell_id',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dongCodeMeta = const VerificationMeta(
    'dongCode',
  );
  @override
  late final GeneratedColumn<String> dongCode = GeneratedColumn<String>(
    'dong_code',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _memoMeta = const VerificationMeta('memo');
  @override
  late final GeneratedColumn<String> memo = GeneratedColumn<String>(
    'memo',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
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
  @override
  List<GeneratedColumn> get $columns => [
    id,
    source,
    createdAt,
    updatedAt,
    deleted,
    pickMethod,
    lat,
    lng,
    accuracyM,
    fixedAt,
    adjusted,
    placeName,
    cellId,
    dongCode,
    memo,
    photoPath,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'pin';
  @override
  VerificationContext validateIntegrity(
    Insertable<Pin> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    if (data.containsKey('deleted')) {
      context.handle(
        _deletedMeta,
        deleted.isAcceptableOrUnknown(data['deleted']!, _deletedMeta),
      );
    }
    if (data.containsKey('pick_method')) {
      context.handle(
        _pickMethodMeta,
        pickMethod.isAcceptableOrUnknown(data['pick_method']!, _pickMethodMeta),
      );
    } else if (isInserting) {
      context.missing(_pickMethodMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(
        _latMeta,
        lat.isAcceptableOrUnknown(data['lat']!, _latMeta),
      );
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lng')) {
      context.handle(
        _lngMeta,
        lng.isAcceptableOrUnknown(data['lng']!, _lngMeta),
      );
    } else if (isInserting) {
      context.missing(_lngMeta);
    }
    if (data.containsKey('accuracy_m')) {
      context.handle(
        _accuracyMMeta,
        accuracyM.isAcceptableOrUnknown(data['accuracy_m']!, _accuracyMMeta),
      );
    }
    if (data.containsKey('fixed_at')) {
      context.handle(
        _fixedAtMeta,
        fixedAt.isAcceptableOrUnknown(data['fixed_at']!, _fixedAtMeta),
      );
    }
    if (data.containsKey('adjusted')) {
      context.handle(
        _adjustedMeta,
        adjusted.isAcceptableOrUnknown(data['adjusted']!, _adjustedMeta),
      );
    }
    if (data.containsKey('place_name')) {
      context.handle(
        _placeNameMeta,
        placeName.isAcceptableOrUnknown(data['place_name']!, _placeNameMeta),
      );
    }
    if (data.containsKey('cell_id')) {
      context.handle(
        _cellIdMeta,
        cellId.isAcceptableOrUnknown(data['cell_id']!, _cellIdMeta),
      );
    } else if (isInserting) {
      context.missing(_cellIdMeta);
    }
    if (data.containsKey('dong_code')) {
      context.handle(
        _dongCodeMeta,
        dongCode.isAcceptableOrUnknown(data['dong_code']!, _dongCodeMeta),
      );
    }
    if (data.containsKey('memo')) {
      context.handle(
        _memoMeta,
        memo.isAcceptableOrUnknown(data['memo']!, _memoMeta),
      );
    }
    if (data.containsKey('photo_path')) {
      context.handle(
        _photoPathMeta,
        photoPath.isAcceptableOrUnknown(data['photo_path']!, _photoPathMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Pin map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Pin(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}created_at'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
      deleted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}deleted'],
      )!,
      pickMethod: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}pick_method'],
      )!,
      lat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lat'],
      )!,
      lng: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lng'],
      )!,
      accuracyM: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}accuracy_m'],
      ),
      fixedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}fixed_at'],
      ),
      adjusted: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}adjusted'],
      ),
      placeName: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}place_name'],
      ),
      cellId: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}cell_id'],
      )!,
      dongCode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dong_code'],
      ),
      memo: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}memo'],
      )!,
      photoPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}photo_path'],
      ),
    );
  }

  @override
  $PinsTable createAlias(String alias) {
    return $PinsTable(attachedDatabase, alias);
  }
}

class Pin extends DataClass implements Insertable<Pin> {
  final String id;
  final String source;
  final int createdAt;
  final int updatedAt;
  final bool deleted;
  final String pickMethod;
  final double lat;
  final double lng;
  final double? accuracyM;
  final int? fixedAt;
  final bool? adjusted;
  final String? placeName;
  final int cellId;
  final String? dongCode;
  final String memo;
  final String? photoPath;
  const Pin({
    required this.id,
    required this.source,
    required this.createdAt,
    required this.updatedAt,
    required this.deleted,
    required this.pickMethod,
    required this.lat,
    required this.lng,
    this.accuracyM,
    this.fixedAt,
    this.adjusted,
    this.placeName,
    required this.cellId,
    this.dongCode,
    required this.memo,
    this.photoPath,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['source'] = Variable<String>(source);
    map['created_at'] = Variable<int>(createdAt);
    map['updated_at'] = Variable<int>(updatedAt);
    map['deleted'] = Variable<bool>(deleted);
    map['pick_method'] = Variable<String>(pickMethod);
    map['lat'] = Variable<double>(lat);
    map['lng'] = Variable<double>(lng);
    if (!nullToAbsent || accuracyM != null) {
      map['accuracy_m'] = Variable<double>(accuracyM);
    }
    if (!nullToAbsent || fixedAt != null) {
      map['fixed_at'] = Variable<int>(fixedAt);
    }
    if (!nullToAbsent || adjusted != null) {
      map['adjusted'] = Variable<bool>(adjusted);
    }
    if (!nullToAbsent || placeName != null) {
      map['place_name'] = Variable<String>(placeName);
    }
    map['cell_id'] = Variable<int>(cellId);
    if (!nullToAbsent || dongCode != null) {
      map['dong_code'] = Variable<String>(dongCode);
    }
    map['memo'] = Variable<String>(memo);
    if (!nullToAbsent || photoPath != null) {
      map['photo_path'] = Variable<String>(photoPath);
    }
    return map;
  }

  PinsCompanion toCompanion(bool nullToAbsent) {
    return PinsCompanion(
      id: Value(id),
      source: Value(source),
      createdAt: Value(createdAt),
      updatedAt: Value(updatedAt),
      deleted: Value(deleted),
      pickMethod: Value(pickMethod),
      lat: Value(lat),
      lng: Value(lng),
      accuracyM: accuracyM == null && nullToAbsent
          ? const Value.absent()
          : Value(accuracyM),
      fixedAt: fixedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(fixedAt),
      adjusted: adjusted == null && nullToAbsent
          ? const Value.absent()
          : Value(adjusted),
      placeName: placeName == null && nullToAbsent
          ? const Value.absent()
          : Value(placeName),
      cellId: Value(cellId),
      dongCode: dongCode == null && nullToAbsent
          ? const Value.absent()
          : Value(dongCode),
      memo: Value(memo),
      photoPath: photoPath == null && nullToAbsent
          ? const Value.absent()
          : Value(photoPath),
    );
  }

  factory Pin.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Pin(
      id: serializer.fromJson<String>(json['id']),
      source: serializer.fromJson<String>(json['source']),
      createdAt: serializer.fromJson<int>(json['createdAt']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
      deleted: serializer.fromJson<bool>(json['deleted']),
      pickMethod: serializer.fromJson<String>(json['pickMethod']),
      lat: serializer.fromJson<double>(json['lat']),
      lng: serializer.fromJson<double>(json['lng']),
      accuracyM: serializer.fromJson<double?>(json['accuracyM']),
      fixedAt: serializer.fromJson<int?>(json['fixedAt']),
      adjusted: serializer.fromJson<bool?>(json['adjusted']),
      placeName: serializer.fromJson<String?>(json['placeName']),
      cellId: serializer.fromJson<int>(json['cellId']),
      dongCode: serializer.fromJson<String?>(json['dongCode']),
      memo: serializer.fromJson<String>(json['memo']),
      photoPath: serializer.fromJson<String?>(json['photoPath']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'source': serializer.toJson<String>(source),
      'createdAt': serializer.toJson<int>(createdAt),
      'updatedAt': serializer.toJson<int>(updatedAt),
      'deleted': serializer.toJson<bool>(deleted),
      'pickMethod': serializer.toJson<String>(pickMethod),
      'lat': serializer.toJson<double>(lat),
      'lng': serializer.toJson<double>(lng),
      'accuracyM': serializer.toJson<double?>(accuracyM),
      'fixedAt': serializer.toJson<int?>(fixedAt),
      'adjusted': serializer.toJson<bool?>(adjusted),
      'placeName': serializer.toJson<String?>(placeName),
      'cellId': serializer.toJson<int>(cellId),
      'dongCode': serializer.toJson<String?>(dongCode),
      'memo': serializer.toJson<String>(memo),
      'photoPath': serializer.toJson<String?>(photoPath),
    };
  }

  Pin copyWith({
    String? id,
    String? source,
    int? createdAt,
    int? updatedAt,
    bool? deleted,
    String? pickMethod,
    double? lat,
    double? lng,
    Value<double?> accuracyM = const Value.absent(),
    Value<int?> fixedAt = const Value.absent(),
    Value<bool?> adjusted = const Value.absent(),
    Value<String?> placeName = const Value.absent(),
    int? cellId,
    Value<String?> dongCode = const Value.absent(),
    String? memo,
    Value<String?> photoPath = const Value.absent(),
  }) => Pin(
    id: id ?? this.id,
    source: source ?? this.source,
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    deleted: deleted ?? this.deleted,
    pickMethod: pickMethod ?? this.pickMethod,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    accuracyM: accuracyM.present ? accuracyM.value : this.accuracyM,
    fixedAt: fixedAt.present ? fixedAt.value : this.fixedAt,
    adjusted: adjusted.present ? adjusted.value : this.adjusted,
    placeName: placeName.present ? placeName.value : this.placeName,
    cellId: cellId ?? this.cellId,
    dongCode: dongCode.present ? dongCode.value : this.dongCode,
    memo: memo ?? this.memo,
    photoPath: photoPath.present ? photoPath.value : this.photoPath,
  );
  Pin copyWithCompanion(PinsCompanion data) {
    return Pin(
      id: data.id.present ? data.id.value : this.id,
      source: data.source.present ? data.source.value : this.source,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
      deleted: data.deleted.present ? data.deleted.value : this.deleted,
      pickMethod: data.pickMethod.present
          ? data.pickMethod.value
          : this.pickMethod,
      lat: data.lat.present ? data.lat.value : this.lat,
      lng: data.lng.present ? data.lng.value : this.lng,
      accuracyM: data.accuracyM.present ? data.accuracyM.value : this.accuracyM,
      fixedAt: data.fixedAt.present ? data.fixedAt.value : this.fixedAt,
      adjusted: data.adjusted.present ? data.adjusted.value : this.adjusted,
      placeName: data.placeName.present ? data.placeName.value : this.placeName,
      cellId: data.cellId.present ? data.cellId.value : this.cellId,
      dongCode: data.dongCode.present ? data.dongCode.value : this.dongCode,
      memo: data.memo.present ? data.memo.value : this.memo,
      photoPath: data.photoPath.present ? data.photoPath.value : this.photoPath,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Pin(')
          ..write('id: $id, ')
          ..write('source: $source, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deleted: $deleted, ')
          ..write('pickMethod: $pickMethod, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('accuracyM: $accuracyM, ')
          ..write('fixedAt: $fixedAt, ')
          ..write('adjusted: $adjusted, ')
          ..write('placeName: $placeName, ')
          ..write('cellId: $cellId, ')
          ..write('dongCode: $dongCode, ')
          ..write('memo: $memo, ')
          ..write('photoPath: $photoPath')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    source,
    createdAt,
    updatedAt,
    deleted,
    pickMethod,
    lat,
    lng,
    accuracyM,
    fixedAt,
    adjusted,
    placeName,
    cellId,
    dongCode,
    memo,
    photoPath,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Pin &&
          other.id == this.id &&
          other.source == this.source &&
          other.createdAt == this.createdAt &&
          other.updatedAt == this.updatedAt &&
          other.deleted == this.deleted &&
          other.pickMethod == this.pickMethod &&
          other.lat == this.lat &&
          other.lng == this.lng &&
          other.accuracyM == this.accuracyM &&
          other.fixedAt == this.fixedAt &&
          other.adjusted == this.adjusted &&
          other.placeName == this.placeName &&
          other.cellId == this.cellId &&
          other.dongCode == this.dongCode &&
          other.memo == this.memo &&
          other.photoPath == this.photoPath);
}

class PinsCompanion extends UpdateCompanion<Pin> {
  final Value<String> id;
  final Value<String> source;
  final Value<int> createdAt;
  final Value<int> updatedAt;
  final Value<bool> deleted;
  final Value<String> pickMethod;
  final Value<double> lat;
  final Value<double> lng;
  final Value<double?> accuracyM;
  final Value<int?> fixedAt;
  final Value<bool?> adjusted;
  final Value<String?> placeName;
  final Value<int> cellId;
  final Value<String?> dongCode;
  final Value<String> memo;
  final Value<String?> photoPath;
  final Value<int> rowid;
  const PinsCompanion({
    this.id = const Value.absent(),
    this.source = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.deleted = const Value.absent(),
    this.pickMethod = const Value.absent(),
    this.lat = const Value.absent(),
    this.lng = const Value.absent(),
    this.accuracyM = const Value.absent(),
    this.fixedAt = const Value.absent(),
    this.adjusted = const Value.absent(),
    this.placeName = const Value.absent(),
    this.cellId = const Value.absent(),
    this.dongCode = const Value.absent(),
    this.memo = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  PinsCompanion.insert({
    required String id,
    this.source = const Value.absent(),
    required int createdAt,
    required int updatedAt,
    this.deleted = const Value.absent(),
    required String pickMethod,
    required double lat,
    required double lng,
    this.accuracyM = const Value.absent(),
    this.fixedAt = const Value.absent(),
    this.adjusted = const Value.absent(),
    this.placeName = const Value.absent(),
    required int cellId,
    this.dongCode = const Value.absent(),
    this.memo = const Value.absent(),
    this.photoPath = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       createdAt = Value(createdAt),
       updatedAt = Value(updatedAt),
       pickMethod = Value(pickMethod),
       lat = Value(lat),
       lng = Value(lng),
       cellId = Value(cellId);
  static Insertable<Pin> custom({
    Expression<String>? id,
    Expression<String>? source,
    Expression<int>? createdAt,
    Expression<int>? updatedAt,
    Expression<bool>? deleted,
    Expression<String>? pickMethod,
    Expression<double>? lat,
    Expression<double>? lng,
    Expression<double>? accuracyM,
    Expression<int>? fixedAt,
    Expression<bool>? adjusted,
    Expression<String>? placeName,
    Expression<int>? cellId,
    Expression<String>? dongCode,
    Expression<String>? memo,
    Expression<String>? photoPath,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (source != null) 'source': source,
      if (createdAt != null) 'created_at': createdAt,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (deleted != null) 'deleted': deleted,
      if (pickMethod != null) 'pick_method': pickMethod,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (accuracyM != null) 'accuracy_m': accuracyM,
      if (fixedAt != null) 'fixed_at': fixedAt,
      if (adjusted != null) 'adjusted': adjusted,
      if (placeName != null) 'place_name': placeName,
      if (cellId != null) 'cell_id': cellId,
      if (dongCode != null) 'dong_code': dongCode,
      if (memo != null) 'memo': memo,
      if (photoPath != null) 'photo_path': photoPath,
      if (rowid != null) 'rowid': rowid,
    });
  }

  PinsCompanion copyWith({
    Value<String>? id,
    Value<String>? source,
    Value<int>? createdAt,
    Value<int>? updatedAt,
    Value<bool>? deleted,
    Value<String>? pickMethod,
    Value<double>? lat,
    Value<double>? lng,
    Value<double?>? accuracyM,
    Value<int?>? fixedAt,
    Value<bool?>? adjusted,
    Value<String?>? placeName,
    Value<int>? cellId,
    Value<String?>? dongCode,
    Value<String>? memo,
    Value<String?>? photoPath,
    Value<int>? rowid,
  }) {
    return PinsCompanion(
      id: id ?? this.id,
      source: source ?? this.source,
      createdAt: createdAt ?? this.createdAt,
      updatedAt: updatedAt ?? this.updatedAt,
      deleted: deleted ?? this.deleted,
      pickMethod: pickMethod ?? this.pickMethod,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      accuracyM: accuracyM ?? this.accuracyM,
      fixedAt: fixedAt ?? this.fixedAt,
      adjusted: adjusted ?? this.adjusted,
      placeName: placeName ?? this.placeName,
      cellId: cellId ?? this.cellId,
      dongCode: dongCode ?? this.dongCode,
      memo: memo ?? this.memo,
      photoPath: photoPath ?? this.photoPath,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<int>(createdAt.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (deleted.present) {
      map['deleted'] = Variable<bool>(deleted.value);
    }
    if (pickMethod.present) {
      map['pick_method'] = Variable<String>(pickMethod.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lng.present) {
      map['lng'] = Variable<double>(lng.value);
    }
    if (accuracyM.present) {
      map['accuracy_m'] = Variable<double>(accuracyM.value);
    }
    if (fixedAt.present) {
      map['fixed_at'] = Variable<int>(fixedAt.value);
    }
    if (adjusted.present) {
      map['adjusted'] = Variable<bool>(adjusted.value);
    }
    if (placeName.present) {
      map['place_name'] = Variable<String>(placeName.value);
    }
    if (cellId.present) {
      map['cell_id'] = Variable<int>(cellId.value);
    }
    if (dongCode.present) {
      map['dong_code'] = Variable<String>(dongCode.value);
    }
    if (memo.present) {
      map['memo'] = Variable<String>(memo.value);
    }
    if (photoPath.present) {
      map['photo_path'] = Variable<String>(photoPath.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('PinsCompanion(')
          ..write('id: $id, ')
          ..write('source: $source, ')
          ..write('createdAt: $createdAt, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('deleted: $deleted, ')
          ..write('pickMethod: $pickMethod, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('accuracyM: $accuracyM, ')
          ..write('fixedAt: $fixedAt, ')
          ..write('adjusted: $adjusted, ')
          ..write('placeName: $placeName, ')
          ..write('cellId: $cellId, ')
          ..write('dongCode: $dongCode, ')
          ..write('memo: $memo, ')
          ..write('photoPath: $photoPath, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $TrackPointsTable extends TrackPoints
    with TableInfo<$TrackPointsTable, TrackPoint> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $TrackPointsTable(this.attachedDatabase, [this._alias]);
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
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('REAL'),
  );
  static const VerificationMeta _recordedAtMeta = const VerificationMeta(
    'recordedAt',
  );
  @override
  late final GeneratedColumn<int> recordedAt = GeneratedColumn<int>(
    'recorded_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _latMeta = const VerificationMeta('lat');
  @override
  late final GeneratedColumn<double> lat = GeneratedColumn<double>(
    'lat',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lngMeta = const VerificationMeta('lng');
  @override
  late final GeneratedColumn<double> lng = GeneratedColumn<double>(
    'lng',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _accuracyMMeta = const VerificationMeta(
    'accuracyM',
  );
  @override
  late final GeneratedColumn<double> accuracyM = GeneratedColumn<double>(
    'accuracy_m',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    source,
    recordedAt,
    lat,
    lng,
    accuracyM,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'track_point';
  @override
  VerificationContext validateIntegrity(
    Insertable<TrackPoint> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('recorded_at')) {
      context.handle(
        _recordedAtMeta,
        recordedAt.isAcceptableOrUnknown(data['recorded_at']!, _recordedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_recordedAtMeta);
    }
    if (data.containsKey('lat')) {
      context.handle(
        _latMeta,
        lat.isAcceptableOrUnknown(data['lat']!, _latMeta),
      );
    } else if (isInserting) {
      context.missing(_latMeta);
    }
    if (data.containsKey('lng')) {
      context.handle(
        _lngMeta,
        lng.isAcceptableOrUnknown(data['lng']!, _lngMeta),
      );
    } else if (isInserting) {
      context.missing(_lngMeta);
    }
    if (data.containsKey('accuracy_m')) {
      context.handle(
        _accuracyMMeta,
        accuracyM.isAcceptableOrUnknown(data['accuracy_m']!, _accuracyMMeta),
      );
    } else if (isInserting) {
      context.missing(_accuracyMMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  TrackPoint map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return TrackPoint(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}id'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      recordedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}recorded_at'],
      )!,
      lat: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lat'],
      )!,
      lng: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}lng'],
      )!,
      accuracyM: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}accuracy_m'],
      )!,
    );
  }

  @override
  $TrackPointsTable createAlias(String alias) {
    return $TrackPointsTable(attachedDatabase, alias);
  }
}

class TrackPoint extends DataClass implements Insertable<TrackPoint> {
  final int id;
  final String source;
  final int recordedAt;
  final double lat;
  final double lng;
  final double accuracyM;
  const TrackPoint({
    required this.id,
    required this.source,
    required this.recordedAt,
    required this.lat,
    required this.lng,
    required this.accuracyM,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['source'] = Variable<String>(source);
    map['recorded_at'] = Variable<int>(recordedAt);
    map['lat'] = Variable<double>(lat);
    map['lng'] = Variable<double>(lng);
    map['accuracy_m'] = Variable<double>(accuracyM);
    return map;
  }

  TrackPointsCompanion toCompanion(bool nullToAbsent) {
    return TrackPointsCompanion(
      id: Value(id),
      source: Value(source),
      recordedAt: Value(recordedAt),
      lat: Value(lat),
      lng: Value(lng),
      accuracyM: Value(accuracyM),
    );
  }

  factory TrackPoint.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return TrackPoint(
      id: serializer.fromJson<int>(json['id']),
      source: serializer.fromJson<String>(json['source']),
      recordedAt: serializer.fromJson<int>(json['recordedAt']),
      lat: serializer.fromJson<double>(json['lat']),
      lng: serializer.fromJson<double>(json['lng']),
      accuracyM: serializer.fromJson<double>(json['accuracyM']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'source': serializer.toJson<String>(source),
      'recordedAt': serializer.toJson<int>(recordedAt),
      'lat': serializer.toJson<double>(lat),
      'lng': serializer.toJson<double>(lng),
      'accuracyM': serializer.toJson<double>(accuracyM),
    };
  }

  TrackPoint copyWith({
    int? id,
    String? source,
    int? recordedAt,
    double? lat,
    double? lng,
    double? accuracyM,
  }) => TrackPoint(
    id: id ?? this.id,
    source: source ?? this.source,
    recordedAt: recordedAt ?? this.recordedAt,
    lat: lat ?? this.lat,
    lng: lng ?? this.lng,
    accuracyM: accuracyM ?? this.accuracyM,
  );
  TrackPoint copyWithCompanion(TrackPointsCompanion data) {
    return TrackPoint(
      id: data.id.present ? data.id.value : this.id,
      source: data.source.present ? data.source.value : this.source,
      recordedAt: data.recordedAt.present
          ? data.recordedAt.value
          : this.recordedAt,
      lat: data.lat.present ? data.lat.value : this.lat,
      lng: data.lng.present ? data.lng.value : this.lng,
      accuracyM: data.accuracyM.present ? data.accuracyM.value : this.accuracyM,
    );
  }

  @override
  String toString() {
    return (StringBuffer('TrackPoint(')
          ..write('id: $id, ')
          ..write('source: $source, ')
          ..write('recordedAt: $recordedAt, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('accuracyM: $accuracyM')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, source, recordedAt, lat, lng, accuracyM);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is TrackPoint &&
          other.id == this.id &&
          other.source == this.source &&
          other.recordedAt == this.recordedAt &&
          other.lat == this.lat &&
          other.lng == this.lng &&
          other.accuracyM == this.accuracyM);
}

class TrackPointsCompanion extends UpdateCompanion<TrackPoint> {
  final Value<int> id;
  final Value<String> source;
  final Value<int> recordedAt;
  final Value<double> lat;
  final Value<double> lng;
  final Value<double> accuracyM;
  const TrackPointsCompanion({
    this.id = const Value.absent(),
    this.source = const Value.absent(),
    this.recordedAt = const Value.absent(),
    this.lat = const Value.absent(),
    this.lng = const Value.absent(),
    this.accuracyM = const Value.absent(),
  });
  TrackPointsCompanion.insert({
    this.id = const Value.absent(),
    this.source = const Value.absent(),
    required int recordedAt,
    required double lat,
    required double lng,
    required double accuracyM,
  }) : recordedAt = Value(recordedAt),
       lat = Value(lat),
       lng = Value(lng),
       accuracyM = Value(accuracyM);
  static Insertable<TrackPoint> custom({
    Expression<int>? id,
    Expression<String>? source,
    Expression<int>? recordedAt,
    Expression<double>? lat,
    Expression<double>? lng,
    Expression<double>? accuracyM,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (source != null) 'source': source,
      if (recordedAt != null) 'recorded_at': recordedAt,
      if (lat != null) 'lat': lat,
      if (lng != null) 'lng': lng,
      if (accuracyM != null) 'accuracy_m': accuracyM,
    });
  }

  TrackPointsCompanion copyWith({
    Value<int>? id,
    Value<String>? source,
    Value<int>? recordedAt,
    Value<double>? lat,
    Value<double>? lng,
    Value<double>? accuracyM,
  }) {
    return TrackPointsCompanion(
      id: id ?? this.id,
      source: source ?? this.source,
      recordedAt: recordedAt ?? this.recordedAt,
      lat: lat ?? this.lat,
      lng: lng ?? this.lng,
      accuracyM: accuracyM ?? this.accuracyM,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (recordedAt.present) {
      map['recorded_at'] = Variable<int>(recordedAt.value);
    }
    if (lat.present) {
      map['lat'] = Variable<double>(lat.value);
    }
    if (lng.present) {
      map['lng'] = Variable<double>(lng.value);
    }
    if (accuracyM.present) {
      map['accuracy_m'] = Variable<double>(accuracyM.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('TrackPointsCompanion(')
          ..write('id: $id, ')
          ..write('source: $source, ')
          ..write('recordedAt: $recordedAt, ')
          ..write('lat: $lat, ')
          ..write('lng: $lng, ')
          ..write('accuracyM: $accuracyM')
          ..write(')'))
        .toString();
  }
}

class $ExplorationSessionsTable extends ExplorationSessions
    with TableInfo<$ExplorationSessionsTable, ExplorationSession> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ExplorationSessionsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceMeta = const VerificationMeta('source');
  @override
  late final GeneratedColumn<String> source = GeneratedColumn<String>(
    'source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('REAL'),
  );
  static const VerificationMeta _startedAtMeta = const VerificationMeta(
    'startedAt',
  );
  @override
  late final GeneratedColumn<int> startedAt = GeneratedColumn<int>(
    'started_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _endedAtMeta = const VerificationMeta(
    'endedAt',
  );
  @override
  late final GeneratedColumn<int> endedAt = GeneratedColumn<int>(
    'ended_at',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _walkDistanceMMeta = const VerificationMeta(
    'walkDistanceM',
  );
  @override
  late final GeneratedColumn<double> walkDistanceM = GeneratedColumn<double>(
    'walk_distance_m',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant(0.0),
  );
  static const VerificationMeta _walkDurationSMeta = const VerificationMeta(
    'walkDurationS',
  );
  @override
  late final GeneratedColumn<int> walkDurationS = GeneratedColumn<int>(
    'walk_duration_s',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _stepsMeta = const VerificationMeta('steps');
  @override
  late final GeneratedColumn<int> steps = GeneratedColumn<int>(
    'steps',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _newCellsMeta = const VerificationMeta(
    'newCells',
  );
  @override
  late final GeneratedColumn<int> newCells = GeneratedColumn<int>(
    'new_cells',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _dongGainsMeta = const VerificationMeta(
    'dongGains',
  );
  @override
  late final GeneratedColumn<String> dongGains = GeneratedColumn<String>(
    'dong_gains',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant('{}'),
  );
  static const VerificationMeta _pinCountMeta = const VerificationMeta(
    'pinCount',
  );
  @override
  late final GeneratedColumn<int> pinCount = GeneratedColumn<int>(
    'pin_count',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _updatedAtMeta = const VerificationMeta(
    'updatedAt',
  );
  @override
  late final GeneratedColumn<int> updatedAt = GeneratedColumn<int>(
    'updated_at',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    source,
    startedAt,
    endedAt,
    walkDistanceM,
    walkDurationS,
    steps,
    newCells,
    dongGains,
    pinCount,
    updatedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'exploration_session';
  @override
  VerificationContext validateIntegrity(
    Insertable<ExplorationSession> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('source')) {
      context.handle(
        _sourceMeta,
        source.isAcceptableOrUnknown(data['source']!, _sourceMeta),
      );
    }
    if (data.containsKey('started_at')) {
      context.handle(
        _startedAtMeta,
        startedAt.isAcceptableOrUnknown(data['started_at']!, _startedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_startedAtMeta);
    }
    if (data.containsKey('ended_at')) {
      context.handle(
        _endedAtMeta,
        endedAt.isAcceptableOrUnknown(data['ended_at']!, _endedAtMeta),
      );
    }
    if (data.containsKey('walk_distance_m')) {
      context.handle(
        _walkDistanceMMeta,
        walkDistanceM.isAcceptableOrUnknown(
          data['walk_distance_m']!,
          _walkDistanceMMeta,
        ),
      );
    }
    if (data.containsKey('walk_duration_s')) {
      context.handle(
        _walkDurationSMeta,
        walkDurationS.isAcceptableOrUnknown(
          data['walk_duration_s']!,
          _walkDurationSMeta,
        ),
      );
    }
    if (data.containsKey('steps')) {
      context.handle(
        _stepsMeta,
        steps.isAcceptableOrUnknown(data['steps']!, _stepsMeta),
      );
    }
    if (data.containsKey('new_cells')) {
      context.handle(
        _newCellsMeta,
        newCells.isAcceptableOrUnknown(data['new_cells']!, _newCellsMeta),
      );
    }
    if (data.containsKey('dong_gains')) {
      context.handle(
        _dongGainsMeta,
        dongGains.isAcceptableOrUnknown(data['dong_gains']!, _dongGainsMeta),
      );
    }
    if (data.containsKey('pin_count')) {
      context.handle(
        _pinCountMeta,
        pinCount.isAcceptableOrUnknown(data['pin_count']!, _pinCountMeta),
      );
    }
    if (data.containsKey('updated_at')) {
      context.handle(
        _updatedAtMeta,
        updatedAt.isAcceptableOrUnknown(data['updated_at']!, _updatedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_updatedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ExplorationSession map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ExplorationSession(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      source: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source'],
      )!,
      startedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}started_at'],
      )!,
      endedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}ended_at'],
      ),
      walkDistanceM: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}walk_distance_m'],
      )!,
      walkDurationS: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}walk_duration_s'],
      )!,
      steps: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}steps'],
      )!,
      newCells: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}new_cells'],
      )!,
      dongGains: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dong_gains'],
      )!,
      pinCount: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pin_count'],
      )!,
      updatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}updated_at'],
      )!,
    );
  }

  @override
  $ExplorationSessionsTable createAlias(String alias) {
    return $ExplorationSessionsTable(attachedDatabase, alias);
  }
}

class ExplorationSession extends DataClass
    implements Insertable<ExplorationSession> {
  final String id;
  final String source;
  final int startedAt;
  final int? endedAt;
  final double walkDistanceM;
  final int walkDurationS;
  final int steps;
  final int newCells;
  final String dongGains;
  final int pinCount;
  final int updatedAt;
  const ExplorationSession({
    required this.id,
    required this.source,
    required this.startedAt,
    this.endedAt,
    required this.walkDistanceM,
    required this.walkDurationS,
    required this.steps,
    required this.newCells,
    required this.dongGains,
    required this.pinCount,
    required this.updatedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['source'] = Variable<String>(source);
    map['started_at'] = Variable<int>(startedAt);
    if (!nullToAbsent || endedAt != null) {
      map['ended_at'] = Variable<int>(endedAt);
    }
    map['walk_distance_m'] = Variable<double>(walkDistanceM);
    map['walk_duration_s'] = Variable<int>(walkDurationS);
    map['steps'] = Variable<int>(steps);
    map['new_cells'] = Variable<int>(newCells);
    map['dong_gains'] = Variable<String>(dongGains);
    map['pin_count'] = Variable<int>(pinCount);
    map['updated_at'] = Variable<int>(updatedAt);
    return map;
  }

  ExplorationSessionsCompanion toCompanion(bool nullToAbsent) {
    return ExplorationSessionsCompanion(
      id: Value(id),
      source: Value(source),
      startedAt: Value(startedAt),
      endedAt: endedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(endedAt),
      walkDistanceM: Value(walkDistanceM),
      walkDurationS: Value(walkDurationS),
      steps: Value(steps),
      newCells: Value(newCells),
      dongGains: Value(dongGains),
      pinCount: Value(pinCount),
      updatedAt: Value(updatedAt),
    );
  }

  factory ExplorationSession.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ExplorationSession(
      id: serializer.fromJson<String>(json['id']),
      source: serializer.fromJson<String>(json['source']),
      startedAt: serializer.fromJson<int>(json['startedAt']),
      endedAt: serializer.fromJson<int?>(json['endedAt']),
      walkDistanceM: serializer.fromJson<double>(json['walkDistanceM']),
      walkDurationS: serializer.fromJson<int>(json['walkDurationS']),
      steps: serializer.fromJson<int>(json['steps']),
      newCells: serializer.fromJson<int>(json['newCells']),
      dongGains: serializer.fromJson<String>(json['dongGains']),
      pinCount: serializer.fromJson<int>(json['pinCount']),
      updatedAt: serializer.fromJson<int>(json['updatedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'source': serializer.toJson<String>(source),
      'startedAt': serializer.toJson<int>(startedAt),
      'endedAt': serializer.toJson<int?>(endedAt),
      'walkDistanceM': serializer.toJson<double>(walkDistanceM),
      'walkDurationS': serializer.toJson<int>(walkDurationS),
      'steps': serializer.toJson<int>(steps),
      'newCells': serializer.toJson<int>(newCells),
      'dongGains': serializer.toJson<String>(dongGains),
      'pinCount': serializer.toJson<int>(pinCount),
      'updatedAt': serializer.toJson<int>(updatedAt),
    };
  }

  ExplorationSession copyWith({
    String? id,
    String? source,
    int? startedAt,
    Value<int?> endedAt = const Value.absent(),
    double? walkDistanceM,
    int? walkDurationS,
    int? steps,
    int? newCells,
    String? dongGains,
    int? pinCount,
    int? updatedAt,
  }) => ExplorationSession(
    id: id ?? this.id,
    source: source ?? this.source,
    startedAt: startedAt ?? this.startedAt,
    endedAt: endedAt.present ? endedAt.value : this.endedAt,
    walkDistanceM: walkDistanceM ?? this.walkDistanceM,
    walkDurationS: walkDurationS ?? this.walkDurationS,
    steps: steps ?? this.steps,
    newCells: newCells ?? this.newCells,
    dongGains: dongGains ?? this.dongGains,
    pinCount: pinCount ?? this.pinCount,
    updatedAt: updatedAt ?? this.updatedAt,
  );
  ExplorationSession copyWithCompanion(ExplorationSessionsCompanion data) {
    return ExplorationSession(
      id: data.id.present ? data.id.value : this.id,
      source: data.source.present ? data.source.value : this.source,
      startedAt: data.startedAt.present ? data.startedAt.value : this.startedAt,
      endedAt: data.endedAt.present ? data.endedAt.value : this.endedAt,
      walkDistanceM: data.walkDistanceM.present
          ? data.walkDistanceM.value
          : this.walkDistanceM,
      walkDurationS: data.walkDurationS.present
          ? data.walkDurationS.value
          : this.walkDurationS,
      steps: data.steps.present ? data.steps.value : this.steps,
      newCells: data.newCells.present ? data.newCells.value : this.newCells,
      dongGains: data.dongGains.present ? data.dongGains.value : this.dongGains,
      pinCount: data.pinCount.present ? data.pinCount.value : this.pinCount,
      updatedAt: data.updatedAt.present ? data.updatedAt.value : this.updatedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ExplorationSession(')
          ..write('id: $id, ')
          ..write('source: $source, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('walkDistanceM: $walkDistanceM, ')
          ..write('walkDurationS: $walkDurationS, ')
          ..write('steps: $steps, ')
          ..write('newCells: $newCells, ')
          ..write('dongGains: $dongGains, ')
          ..write('pinCount: $pinCount, ')
          ..write('updatedAt: $updatedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    source,
    startedAt,
    endedAt,
    walkDistanceM,
    walkDurationS,
    steps,
    newCells,
    dongGains,
    pinCount,
    updatedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ExplorationSession &&
          other.id == this.id &&
          other.source == this.source &&
          other.startedAt == this.startedAt &&
          other.endedAt == this.endedAt &&
          other.walkDistanceM == this.walkDistanceM &&
          other.walkDurationS == this.walkDurationS &&
          other.steps == this.steps &&
          other.newCells == this.newCells &&
          other.dongGains == this.dongGains &&
          other.pinCount == this.pinCount &&
          other.updatedAt == this.updatedAt);
}

class ExplorationSessionsCompanion extends UpdateCompanion<ExplorationSession> {
  final Value<String> id;
  final Value<String> source;
  final Value<int> startedAt;
  final Value<int?> endedAt;
  final Value<double> walkDistanceM;
  final Value<int> walkDurationS;
  final Value<int> steps;
  final Value<int> newCells;
  final Value<String> dongGains;
  final Value<int> pinCount;
  final Value<int> updatedAt;
  final Value<int> rowid;
  const ExplorationSessionsCompanion({
    this.id = const Value.absent(),
    this.source = const Value.absent(),
    this.startedAt = const Value.absent(),
    this.endedAt = const Value.absent(),
    this.walkDistanceM = const Value.absent(),
    this.walkDurationS = const Value.absent(),
    this.steps = const Value.absent(),
    this.newCells = const Value.absent(),
    this.dongGains = const Value.absent(),
    this.pinCount = const Value.absent(),
    this.updatedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ExplorationSessionsCompanion.insert({
    required String id,
    this.source = const Value.absent(),
    required int startedAt,
    this.endedAt = const Value.absent(),
    this.walkDistanceM = const Value.absent(),
    this.walkDurationS = const Value.absent(),
    this.steps = const Value.absent(),
    this.newCells = const Value.absent(),
    this.dongGains = const Value.absent(),
    this.pinCount = const Value.absent(),
    required int updatedAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       startedAt = Value(startedAt),
       updatedAt = Value(updatedAt);
  static Insertable<ExplorationSession> custom({
    Expression<String>? id,
    Expression<String>? source,
    Expression<int>? startedAt,
    Expression<int>? endedAt,
    Expression<double>? walkDistanceM,
    Expression<int>? walkDurationS,
    Expression<int>? steps,
    Expression<int>? newCells,
    Expression<String>? dongGains,
    Expression<int>? pinCount,
    Expression<int>? updatedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (source != null) 'source': source,
      if (startedAt != null) 'started_at': startedAt,
      if (endedAt != null) 'ended_at': endedAt,
      if (walkDistanceM != null) 'walk_distance_m': walkDistanceM,
      if (walkDurationS != null) 'walk_duration_s': walkDurationS,
      if (steps != null) 'steps': steps,
      if (newCells != null) 'new_cells': newCells,
      if (dongGains != null) 'dong_gains': dongGains,
      if (pinCount != null) 'pin_count': pinCount,
      if (updatedAt != null) 'updated_at': updatedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ExplorationSessionsCompanion copyWith({
    Value<String>? id,
    Value<String>? source,
    Value<int>? startedAt,
    Value<int?>? endedAt,
    Value<double>? walkDistanceM,
    Value<int>? walkDurationS,
    Value<int>? steps,
    Value<int>? newCells,
    Value<String>? dongGains,
    Value<int>? pinCount,
    Value<int>? updatedAt,
    Value<int>? rowid,
  }) {
    return ExplorationSessionsCompanion(
      id: id ?? this.id,
      source: source ?? this.source,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      walkDistanceM: walkDistanceM ?? this.walkDistanceM,
      walkDurationS: walkDurationS ?? this.walkDurationS,
      steps: steps ?? this.steps,
      newCells: newCells ?? this.newCells,
      dongGains: dongGains ?? this.dongGains,
      pinCount: pinCount ?? this.pinCount,
      updatedAt: updatedAt ?? this.updatedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (source.present) {
      map['source'] = Variable<String>(source.value);
    }
    if (startedAt.present) {
      map['started_at'] = Variable<int>(startedAt.value);
    }
    if (endedAt.present) {
      map['ended_at'] = Variable<int>(endedAt.value);
    }
    if (walkDistanceM.present) {
      map['walk_distance_m'] = Variable<double>(walkDistanceM.value);
    }
    if (walkDurationS.present) {
      map['walk_duration_s'] = Variable<int>(walkDurationS.value);
    }
    if (steps.present) {
      map['steps'] = Variable<int>(steps.value);
    }
    if (newCells.present) {
      map['new_cells'] = Variable<int>(newCells.value);
    }
    if (dongGains.present) {
      map['dong_gains'] = Variable<String>(dongGains.value);
    }
    if (pinCount.present) {
      map['pin_count'] = Variable<int>(pinCount.value);
    }
    if (updatedAt.present) {
      map['updated_at'] = Variable<int>(updatedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ExplorationSessionsCompanion(')
          ..write('id: $id, ')
          ..write('source: $source, ')
          ..write('startedAt: $startedAt, ')
          ..write('endedAt: $endedAt, ')
          ..write('walkDistanceM: $walkDistanceM, ')
          ..write('walkDurationS: $walkDurationS, ')
          ..write('steps: $steps, ')
          ..write('newCells: $newCells, ')
          ..write('dongGains: $dongGains, ')
          ..write('pinCount: $pinCount, ')
          ..write('updatedAt: $updatedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SessionRoutesTable extends SessionRoutes
    with TableInfo<$SessionRoutesTable, SessionRoute> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SessionRoutesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _sessionIdMeta = const VerificationMeta(
    'sessionId',
  );
  @override
  late final GeneratedColumn<String> sessionId = GeneratedColumn<String>(
    'session_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'REFERENCES exploration_session (id) ON DELETE CASCADE',
    ),
  );
  static const VerificationMeta _encodedPointsMeta = const VerificationMeta(
    'encodedPoints',
  );
  @override
  late final GeneratedColumn<String> encodedPoints = GeneratedColumn<String>(
    'encoded_points',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [sessionId, encodedPoints];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'session_route';
  @override
  VerificationContext validateIntegrity(
    Insertable<SessionRoute> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('session_id')) {
      context.handle(
        _sessionIdMeta,
        sessionId.isAcceptableOrUnknown(data['session_id']!, _sessionIdMeta),
      );
    } else if (isInserting) {
      context.missing(_sessionIdMeta);
    }
    if (data.containsKey('encoded_points')) {
      context.handle(
        _encodedPointsMeta,
        encodedPoints.isAcceptableOrUnknown(
          data['encoded_points']!,
          _encodedPointsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_encodedPointsMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {sessionId};
  @override
  SessionRoute map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return SessionRoute(
      sessionId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}session_id'],
      )!,
      encodedPoints: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}encoded_points'],
      )!,
    );
  }

  @override
  $SessionRoutesTable createAlias(String alias) {
    return $SessionRoutesTable(attachedDatabase, alias);
  }
}

class SessionRoute extends DataClass implements Insertable<SessionRoute> {
  final String sessionId;
  final String encodedPoints;
  const SessionRoute({required this.sessionId, required this.encodedPoints});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['session_id'] = Variable<String>(sessionId);
    map['encoded_points'] = Variable<String>(encodedPoints);
    return map;
  }

  SessionRoutesCompanion toCompanion(bool nullToAbsent) {
    return SessionRoutesCompanion(
      sessionId: Value(sessionId),
      encodedPoints: Value(encodedPoints),
    );
  }

  factory SessionRoute.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return SessionRoute(
      sessionId: serializer.fromJson<String>(json['sessionId']),
      encodedPoints: serializer.fromJson<String>(json['encodedPoints']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'sessionId': serializer.toJson<String>(sessionId),
      'encodedPoints': serializer.toJson<String>(encodedPoints),
    };
  }

  SessionRoute copyWith({String? sessionId, String? encodedPoints}) =>
      SessionRoute(
        sessionId: sessionId ?? this.sessionId,
        encodedPoints: encodedPoints ?? this.encodedPoints,
      );
  SessionRoute copyWithCompanion(SessionRoutesCompanion data) {
    return SessionRoute(
      sessionId: data.sessionId.present ? data.sessionId.value : this.sessionId,
      encodedPoints: data.encodedPoints.present
          ? data.encodedPoints.value
          : this.encodedPoints,
    );
  }

  @override
  String toString() {
    return (StringBuffer('SessionRoute(')
          ..write('sessionId: $sessionId, ')
          ..write('encodedPoints: $encodedPoints')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(sessionId, encodedPoints);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is SessionRoute &&
          other.sessionId == this.sessionId &&
          other.encodedPoints == this.encodedPoints);
}

class SessionRoutesCompanion extends UpdateCompanion<SessionRoute> {
  final Value<String> sessionId;
  final Value<String> encodedPoints;
  final Value<int> rowid;
  const SessionRoutesCompanion({
    this.sessionId = const Value.absent(),
    this.encodedPoints = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SessionRoutesCompanion.insert({
    required String sessionId,
    required String encodedPoints,
    this.rowid = const Value.absent(),
  }) : sessionId = Value(sessionId),
       encodedPoints = Value(encodedPoints);
  static Insertable<SessionRoute> custom({
    Expression<String>? sessionId,
    Expression<String>? encodedPoints,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (sessionId != null) 'session_id': sessionId,
      if (encodedPoints != null) 'encoded_points': encodedPoints,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SessionRoutesCompanion copyWith({
    Value<String>? sessionId,
    Value<String>? encodedPoints,
    Value<int>? rowid,
  }) {
    return SessionRoutesCompanion(
      sessionId: sessionId ?? this.sessionId,
      encodedPoints: encodedPoints ?? this.encodedPoints,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (sessionId.present) {
      map['session_id'] = Variable<String>(sessionId.value);
    }
    if (encodedPoints.present) {
      map['encoded_points'] = Variable<String>(encodedPoints.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SessionRoutesCompanion(')
          ..write('sessionId: $sessionId, ')
          ..write('encodedPoints: $encodedPoints, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $SettingsTable extends Settings with TableInfo<$SettingsTable, Setting> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $SettingsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'settings';
  @override
  VerificationContext validateIntegrity(
    Insertable<Setting> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  Setting map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Setting(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
    );
  }

  @override
  $SettingsTable createAlias(String alias) {
    return $SettingsTable(attachedDatabase, alias);
  }
}

class Setting extends DataClass implements Insertable<Setting> {
  final String key;
  final String value;
  const Setting({required this.key, required this.value});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    return map;
  }

  SettingsCompanion toCompanion(bool nullToAbsent) {
    return SettingsCompanion(key: Value(key), value: Value(value));
  }

  factory Setting.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Setting(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
    };
  }

  Setting copyWith({String? key, String? value}) =>
      Setting(key: key ?? this.key, value: value ?? this.value);
  Setting copyWithCompanion(SettingsCompanion data) {
    return Setting(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Setting(')
          ..write('key: $key, ')
          ..write('value: $value')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Setting && other.key == this.key && other.value == this.value);
}

class SettingsCompanion extends UpdateCompanion<Setting> {
  final Value<String> key;
  final Value<String> value;
  final Value<int> rowid;
  const SettingsCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  SettingsCompanion.insert({
    required String key,
    required String value,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value);
  static Insertable<Setting> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (rowid != null) 'rowid': rowid,
    });
  }

  SettingsCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<int>? rowid,
  }) {
    return SettingsCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('SettingsCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $VisitedCellsTable visitedCells = $VisitedCellsTable(this);
  late final $PassedCellsTable passedCells = $PassedCellsTable(this);
  late final $PinsTable pins = $PinsTable(this);
  late final $TrackPointsTable trackPoints = $TrackPointsTable(this);
  late final $ExplorationSessionsTable explorationSessions =
      $ExplorationSessionsTable(this);
  late final $SessionRoutesTable sessionRoutes = $SessionRoutesTable(this);
  late final $SettingsTable settings = $SettingsTable(this);
  late final Index idxVisitedCellBbox = Index(
    'idx_visited_cell_bbox',
    'CREATE INDEX idx_visited_cell_bbox ON visited_cell (source, center_lat, center_lng)',
  );
  late final Index idxVisitedCellDong = Index(
    'idx_visited_cell_dong',
    'CREATE INDEX idx_visited_cell_dong ON visited_cell (source, dong_code, reachable)',
  );
  late final Index idxPinSourceActive = Index(
    'idx_pin_source_active',
    'CREATE INDEX idx_pin_source_active ON pin (source, deleted, created_at)',
  );
  late final Index idxTrackPointSourceTime = Index(
    'idx_track_point_source_time',
    'CREATE INDEX idx_track_point_source_time ON track_point (source, recorded_at)',
  );
  late final Index idxExplorationSessionSourceTime = Index(
    'idx_exploration_session_source_time',
    'CREATE INDEX idx_exploration_session_source_time ON exploration_session (source, started_at)',
  );
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    visitedCells,
    passedCells,
    pins,
    trackPoints,
    explorationSessions,
    sessionRoutes,
    settings,
    idxVisitedCellBbox,
    idxVisitedCellDong,
    idxPinSourceActive,
    idxTrackPointSourceTime,
    idxExplorationSessionSourceTime,
  ];
  @override
  StreamQueryUpdateRules get streamUpdateRules => const StreamQueryUpdateRules([
    WritePropagation(
      on: TableUpdateQuery.onTableName(
        'exploration_session',
        limitUpdateKind: UpdateKind.delete,
      ),
      result: [TableUpdate('session_route', kind: UpdateKind.delete)],
    ),
  ]);
}

typedef $$VisitedCellsTableCreateCompanionBuilder =
    VisitedCellsCompanion Function({
      required int cellId,
      required int firstAt,
      Value<String> source,
      Value<String?> dongCode,
      Value<bool> reachable,
      required double centerLat,
      required double centerLng,
      Value<int> rowid,
    });
typedef $$VisitedCellsTableUpdateCompanionBuilder =
    VisitedCellsCompanion Function({
      Value<int> cellId,
      Value<int> firstAt,
      Value<String> source,
      Value<String?> dongCode,
      Value<bool> reachable,
      Value<double> centerLat,
      Value<double> centerLng,
      Value<int> rowid,
    });

class $$VisitedCellsTableFilterComposer
    extends Composer<_$AppDatabase, $VisitedCellsTable> {
  $$VisitedCellsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get cellId => $composableBuilder(
    column: $table.cellId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get firstAt => $composableBuilder(
    column: $table.firstAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dongCode => $composableBuilder(
    column: $table.dongCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get reachable => $composableBuilder(
    column: $table.reachable,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get centerLat => $composableBuilder(
    column: $table.centerLat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get centerLng => $composableBuilder(
    column: $table.centerLng,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VisitedCellsTableOrderingComposer
    extends Composer<_$AppDatabase, $VisitedCellsTable> {
  $$VisitedCellsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get cellId => $composableBuilder(
    column: $table.cellId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get firstAt => $composableBuilder(
    column: $table.firstAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dongCode => $composableBuilder(
    column: $table.dongCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get reachable => $composableBuilder(
    column: $table.reachable,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get centerLat => $composableBuilder(
    column: $table.centerLat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get centerLng => $composableBuilder(
    column: $table.centerLng,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VisitedCellsTableAnnotationComposer
    extends Composer<_$AppDatabase, $VisitedCellsTable> {
  $$VisitedCellsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get cellId =>
      $composableBuilder(column: $table.cellId, builder: (column) => column);

  GeneratedColumn<int> get firstAt =>
      $composableBuilder(column: $table.firstAt, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<String> get dongCode =>
      $composableBuilder(column: $table.dongCode, builder: (column) => column);

  GeneratedColumn<bool> get reachable =>
      $composableBuilder(column: $table.reachable, builder: (column) => column);

  GeneratedColumn<double> get centerLat =>
      $composableBuilder(column: $table.centerLat, builder: (column) => column);

  GeneratedColumn<double> get centerLng =>
      $composableBuilder(column: $table.centerLng, builder: (column) => column);
}

class $$VisitedCellsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VisitedCellsTable,
          VisitedCell,
          $$VisitedCellsTableFilterComposer,
          $$VisitedCellsTableOrderingComposer,
          $$VisitedCellsTableAnnotationComposer,
          $$VisitedCellsTableCreateCompanionBuilder,
          $$VisitedCellsTableUpdateCompanionBuilder,
          (
            VisitedCell,
            BaseReferences<_$AppDatabase, $VisitedCellsTable, VisitedCell>,
          ),
          VisitedCell,
          PrefetchHooks Function()
        > {
  $$VisitedCellsTableTableManager(_$AppDatabase db, $VisitedCellsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VisitedCellsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VisitedCellsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VisitedCellsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> cellId = const Value.absent(),
                Value<int> firstAt = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<String?> dongCode = const Value.absent(),
                Value<bool> reachable = const Value.absent(),
                Value<double> centerLat = const Value.absent(),
                Value<double> centerLng = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VisitedCellsCompanion(
                cellId: cellId,
                firstAt: firstAt,
                source: source,
                dongCode: dongCode,
                reachable: reachable,
                centerLat: centerLat,
                centerLng: centerLng,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int cellId,
                required int firstAt,
                Value<String> source = const Value.absent(),
                Value<String?> dongCode = const Value.absent(),
                Value<bool> reachable = const Value.absent(),
                required double centerLat,
                required double centerLng,
                Value<int> rowid = const Value.absent(),
              }) => VisitedCellsCompanion.insert(
                cellId: cellId,
                firstAt: firstAt,
                source: source,
                dongCode: dongCode,
                reachable: reachable,
                centerLat: centerLat,
                centerLng: centerLng,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$VisitedCellsTable, VisitedCell>(table),
                  BaseReferences<
                    _$AppDatabase,
                    $VisitedCellsTable,
                    VisitedCell
                  >(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VisitedCellsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VisitedCellsTable,
      VisitedCell,
      $$VisitedCellsTableFilterComposer,
      $$VisitedCellsTableOrderingComposer,
      $$VisitedCellsTableAnnotationComposer,
      $$VisitedCellsTableCreateCompanionBuilder,
      $$VisitedCellsTableUpdateCompanionBuilder,
      (
        VisitedCell,
        BaseReferences<_$AppDatabase, $VisitedCellsTable, VisitedCell>,
      ),
      VisitedCell,
      PrefetchHooks Function()
    >;
typedef $$PassedCellsTableCreateCompanionBuilder =
    PassedCellsCompanion Function({
      required int cellId,
      required int firstAt,
      Value<String> source,
      Value<int> rowid,
    });
typedef $$PassedCellsTableUpdateCompanionBuilder =
    PassedCellsCompanion Function({
      Value<int> cellId,
      Value<int> firstAt,
      Value<String> source,
      Value<int> rowid,
    });

class $$PassedCellsTableFilterComposer
    extends Composer<_$AppDatabase, $PassedCellsTable> {
  $$PassedCellsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get cellId => $composableBuilder(
    column: $table.cellId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get firstAt => $composableBuilder(
    column: $table.firstAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PassedCellsTableOrderingComposer
    extends Composer<_$AppDatabase, $PassedCellsTable> {
  $$PassedCellsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get cellId => $composableBuilder(
    column: $table.cellId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get firstAt => $composableBuilder(
    column: $table.firstAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PassedCellsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PassedCellsTable> {
  $$PassedCellsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get cellId =>
      $composableBuilder(column: $table.cellId, builder: (column) => column);

  GeneratedColumn<int> get firstAt =>
      $composableBuilder(column: $table.firstAt, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);
}

class $$PassedCellsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PassedCellsTable,
          PassedCell,
          $$PassedCellsTableFilterComposer,
          $$PassedCellsTableOrderingComposer,
          $$PassedCellsTableAnnotationComposer,
          $$PassedCellsTableCreateCompanionBuilder,
          $$PassedCellsTableUpdateCompanionBuilder,
          (
            PassedCell,
            BaseReferences<_$AppDatabase, $PassedCellsTable, PassedCell>,
          ),
          PassedCell,
          PrefetchHooks Function()
        > {
  $$PassedCellsTableTableManager(_$AppDatabase db, $PassedCellsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PassedCellsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PassedCellsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PassedCellsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> cellId = const Value.absent(),
                Value<int> firstAt = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PassedCellsCompanion(
                cellId: cellId,
                firstAt: firstAt,
                source: source,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required int cellId,
                required int firstAt,
                Value<String> source = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PassedCellsCompanion.insert(
                cellId: cellId,
                firstAt: firstAt,
                source: source,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PassedCellsTable, PassedCell>(table),
                  BaseReferences<_$AppDatabase, $PassedCellsTable, PassedCell>(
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

typedef $$PassedCellsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PassedCellsTable,
      PassedCell,
      $$PassedCellsTableFilterComposer,
      $$PassedCellsTableOrderingComposer,
      $$PassedCellsTableAnnotationComposer,
      $$PassedCellsTableCreateCompanionBuilder,
      $$PassedCellsTableUpdateCompanionBuilder,
      (
        PassedCell,
        BaseReferences<_$AppDatabase, $PassedCellsTable, PassedCell>,
      ),
      PassedCell,
      PrefetchHooks Function()
    >;
typedef $$PinsTableCreateCompanionBuilder = PinsCompanion Function({
  required String id,
  Value<String> source,
  required int createdAt,
  required int updatedAt,
  Value<bool> deleted,
  required String pickMethod,
  required double lat,
  required double lng,
  Value<double?> accuracyM,
  Value<int?> fixedAt,
  Value<bool?> adjusted,
  Value<String?> placeName,
  required int cellId,
  Value<String?> dongCode,
  Value<String> memo,
  Value<String?> photoPath,
  Value<int> rowid,
});
typedef $$PinsTableUpdateCompanionBuilder = PinsCompanion Function({
  Value<String> id,
  Value<String> source,
  Value<int> createdAt,
  Value<int> updatedAt,
  Value<bool> deleted,
  Value<String> pickMethod,
  Value<double> lat,
  Value<double> lng,
  Value<double?> accuracyM,
  Value<int?> fixedAt,
  Value<bool?> adjusted,
  Value<String?> placeName,
  Value<int> cellId,
  Value<String?> dongCode,
  Value<String> memo,
  Value<String?> photoPath,
  Value<int> rowid,
});

class $$PinsTableFilterComposer extends Composer<_$AppDatabase, $PinsTable> {
  $$PinsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get pickMethod => $composableBuilder(
    column: $table.pickMethod,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lng => $composableBuilder(
    column: $table.lng,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get accuracyM => $composableBuilder(
    column: $table.accuracyM,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get fixedAt => $composableBuilder(
    column: $table.fixedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get adjusted => $composableBuilder(
    column: $table.adjusted,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get placeName => $composableBuilder(
    column: $table.placeName,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get cellId => $composableBuilder(
    column: $table.cellId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dongCode => $composableBuilder(
    column: $table.dongCode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnFilters(column),
  );
}

class $$PinsTableOrderingComposer extends Composer<_$AppDatabase, $PinsTable> {
  $$PinsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get deleted => $composableBuilder(
    column: $table.deleted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get pickMethod => $composableBuilder(
    column: $table.pickMethod,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lng => $composableBuilder(
    column: $table.lng,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get accuracyM => $composableBuilder(
    column: $table.accuracyM,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get fixedAt => $composableBuilder(
    column: $table.fixedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get adjusted => $composableBuilder(
    column: $table.adjusted,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get placeName => $composableBuilder(
    column: $table.placeName,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get cellId => $composableBuilder(
    column: $table.cellId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dongCode => $composableBuilder(
    column: $table.dongCode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get memo => $composableBuilder(
    column: $table.memo,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get photoPath => $composableBuilder(
    column: $table.photoPath,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$PinsTableAnnotationComposer
    extends Composer<_$AppDatabase, $PinsTable> {
  $$PinsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  GeneratedColumn<bool> get deleted =>
      $composableBuilder(column: $table.deleted, builder: (column) => column);

  GeneratedColumn<String> get pickMethod => $composableBuilder(
    column: $table.pickMethod,
    builder: (column) => column,
  );

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => column);

  GeneratedColumn<double> get accuracyM =>
      $composableBuilder(column: $table.accuracyM, builder: (column) => column);

  GeneratedColumn<int> get fixedAt =>
      $composableBuilder(column: $table.fixedAt, builder: (column) => column);

  GeneratedColumn<bool> get adjusted =>
      $composableBuilder(column: $table.adjusted, builder: (column) => column);

  GeneratedColumn<String> get placeName =>
      $composableBuilder(column: $table.placeName, builder: (column) => column);

  GeneratedColumn<int> get cellId =>
      $composableBuilder(column: $table.cellId, builder: (column) => column);

  GeneratedColumn<String> get dongCode =>
      $composableBuilder(column: $table.dongCode, builder: (column) => column);

  GeneratedColumn<String> get memo =>
      $composableBuilder(column: $table.memo, builder: (column) => column);

  GeneratedColumn<String> get photoPath =>
      $composableBuilder(column: $table.photoPath, builder: (column) => column);
}

class $$PinsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $PinsTable,
          Pin,
          $$PinsTableFilterComposer,
          $$PinsTableOrderingComposer,
          $$PinsTableAnnotationComposer,
          $$PinsTableCreateCompanionBuilder,
          $$PinsTableUpdateCompanionBuilder,
          (Pin, BaseReferences<_$AppDatabase, $PinsTable, Pin>),
          Pin,
          PrefetchHooks Function()
        > {
  $$PinsTableTableManager(_$AppDatabase db, $PinsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$PinsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$PinsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$PinsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> createdAt = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<bool> deleted = const Value.absent(),
                Value<String> pickMethod = const Value.absent(),
                Value<double> lat = const Value.absent(),
                Value<double> lng = const Value.absent(),
                Value<double?> accuracyM = const Value.absent(),
                Value<int?> fixedAt = const Value.absent(),
                Value<bool?> adjusted = const Value.absent(),
                Value<String?> placeName = const Value.absent(),
                Value<int> cellId = const Value.absent(),
                Value<String?> dongCode = const Value.absent(),
                Value<String> memo = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PinsCompanion(
                id: id,
                source: source,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deleted: deleted,
                pickMethod: pickMethod,
                lat: lat,
                lng: lng,
                accuracyM: accuracyM,
                fixedAt: fixedAt,
                adjusted: adjusted,
                placeName: placeName,
                cellId: cellId,
                dongCode: dongCode,
                memo: memo,
                photoPath: photoPath,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> source = const Value.absent(),
                required int createdAt,
                required int updatedAt,
                Value<bool> deleted = const Value.absent(),
                required String pickMethod,
                required double lat,
                required double lng,
                Value<double?> accuracyM = const Value.absent(),
                Value<int?> fixedAt = const Value.absent(),
                Value<bool?> adjusted = const Value.absent(),
                Value<String?> placeName = const Value.absent(),
                required int cellId,
                Value<String?> dongCode = const Value.absent(),
                Value<String> memo = const Value.absent(),
                Value<String?> photoPath = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => PinsCompanion.insert(
                id: id,
                source: source,
                createdAt: createdAt,
                updatedAt: updatedAt,
                deleted: deleted,
                pickMethod: pickMethod,
                lat: lat,
                lng: lng,
                accuracyM: accuracyM,
                fixedAt: fixedAt,
                adjusted: adjusted,
                placeName: placeName,
                cellId: cellId,
                dongCode: dongCode,
                memo: memo,
                photoPath: photoPath,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$PinsTable, Pin>(table),
                  BaseReferences<_$AppDatabase, $PinsTable, Pin>(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$PinsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $PinsTable,
      Pin,
      $$PinsTableFilterComposer,
      $$PinsTableOrderingComposer,
      $$PinsTableAnnotationComposer,
      $$PinsTableCreateCompanionBuilder,
      $$PinsTableUpdateCompanionBuilder,
      (Pin, BaseReferences<_$AppDatabase, $PinsTable, Pin>),
      Pin,
      PrefetchHooks Function()
    >;
typedef $$TrackPointsTableCreateCompanionBuilder =
    TrackPointsCompanion Function({
      Value<int> id,
      Value<String> source,
      required int recordedAt,
      required double lat,
      required double lng,
      required double accuracyM,
    });
typedef $$TrackPointsTableUpdateCompanionBuilder =
    TrackPointsCompanion Function({
      Value<int> id,
      Value<String> source,
      Value<int> recordedAt,
      Value<double> lat,
      Value<double> lng,
      Value<double> accuracyM,
    });

class $$TrackPointsTableFilterComposer
    extends Composer<_$AppDatabase, $TrackPointsTable> {
  $$TrackPointsTableFilterComposer({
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

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get lng => $composableBuilder(
    column: $table.lng,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get accuracyM => $composableBuilder(
    column: $table.accuracyM,
    builder: (column) => ColumnFilters(column),
  );
}

class $$TrackPointsTableOrderingComposer
    extends Composer<_$AppDatabase, $TrackPointsTable> {
  $$TrackPointsTableOrderingComposer({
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

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lat => $composableBuilder(
    column: $table.lat,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get lng => $composableBuilder(
    column: $table.lng,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get accuracyM => $composableBuilder(
    column: $table.accuracyM,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$TrackPointsTableAnnotationComposer
    extends Composer<_$AppDatabase, $TrackPointsTable> {
  $$TrackPointsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get recordedAt => $composableBuilder(
    column: $table.recordedAt,
    builder: (column) => column,
  );

  GeneratedColumn<double> get lat =>
      $composableBuilder(column: $table.lat, builder: (column) => column);

  GeneratedColumn<double> get lng =>
      $composableBuilder(column: $table.lng, builder: (column) => column);

  GeneratedColumn<double> get accuracyM =>
      $composableBuilder(column: $table.accuracyM, builder: (column) => column);
}

class $$TrackPointsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $TrackPointsTable,
          TrackPoint,
          $$TrackPointsTableFilterComposer,
          $$TrackPointsTableOrderingComposer,
          $$TrackPointsTableAnnotationComposer,
          $$TrackPointsTableCreateCompanionBuilder,
          $$TrackPointsTableUpdateCompanionBuilder,
          (
            TrackPoint,
            BaseReferences<_$AppDatabase, $TrackPointsTable, TrackPoint>,
          ),
          TrackPoint,
          PrefetchHooks Function()
        > {
  $$TrackPointsTableTableManager(_$AppDatabase db, $TrackPointsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$TrackPointsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$TrackPointsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$TrackPointsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> recordedAt = const Value.absent(),
                Value<double> lat = const Value.absent(),
                Value<double> lng = const Value.absent(),
                Value<double> accuracyM = const Value.absent(),
              }) => TrackPointsCompanion(
                id: id,
                source: source,
                recordedAt: recordedAt,
                lat: lat,
                lng: lng,
                accuracyM: accuracyM,
              ),
          createCompanionCallback:
              ({
                Value<int> id = const Value.absent(),
                Value<String> source = const Value.absent(),
                required int recordedAt,
                required double lat,
                required double lng,
                required double accuracyM,
              }) => TrackPointsCompanion.insert(
                id: id,
                source: source,
                recordedAt: recordedAt,
                lat: lat,
                lng: lng,
                accuracyM: accuracyM,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$TrackPointsTable, TrackPoint>(table),
                  BaseReferences<_$AppDatabase, $TrackPointsTable, TrackPoint>(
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

typedef $$TrackPointsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $TrackPointsTable,
      TrackPoint,
      $$TrackPointsTableFilterComposer,
      $$TrackPointsTableOrderingComposer,
      $$TrackPointsTableAnnotationComposer,
      $$TrackPointsTableCreateCompanionBuilder,
      $$TrackPointsTableUpdateCompanionBuilder,
      (
        TrackPoint,
        BaseReferences<_$AppDatabase, $TrackPointsTable, TrackPoint>,
      ),
      TrackPoint,
      PrefetchHooks Function()
    >;
typedef $$ExplorationSessionsTableCreateCompanionBuilder =
    ExplorationSessionsCompanion Function({
      required String id,
      Value<String> source,
      required int startedAt,
      Value<int?> endedAt,
      Value<double> walkDistanceM,
      Value<int> walkDurationS,
      Value<int> steps,
      Value<int> newCells,
      Value<String> dongGains,
      Value<int> pinCount,
      required int updatedAt,
      Value<int> rowid,
    });
typedef $$ExplorationSessionsTableUpdateCompanionBuilder =
    ExplorationSessionsCompanion Function({
      Value<String> id,
      Value<String> source,
      Value<int> startedAt,
      Value<int?> endedAt,
      Value<double> walkDistanceM,
      Value<int> walkDurationS,
      Value<int> steps,
      Value<int> newCells,
      Value<String> dongGains,
      Value<int> pinCount,
      Value<int> updatedAt,
      Value<int> rowid,
    });

final class $$ExplorationSessionsTableReferences
    extends
        BaseReferences<
          _$AppDatabase,
          $ExplorationSessionsTable,
          ExplorationSession
        > {
  $$ExplorationSessionsTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static MultiTypedResultKey<$SessionRoutesTable, List<SessionRoute>>
  _sessionRoutesRefsTable(_$AppDatabase db) => MultiTypedResultKey.fromTable(
    db.sessionRoutes,
    aliasName: 'exploration_session__id__session_route__session_id',
  );

  $$SessionRoutesTableProcessedTableManager get sessionRoutesRefs {
    final manager = $$SessionRoutesTableTableManager(
      $_db,
      $_db.sessionRoutes,
    ).filter((f) => f.sessionId.id.sqlEquals($_itemColumn<String>('id')!));

    final cache = $_typedResult.readTableOrNull(_sessionRoutesRefsTable($_db));
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: cache),
    );
  }
}

class $$ExplorationSessionsTableFilterComposer
    extends Composer<_$AppDatabase, $ExplorationSessionsTable> {
  $$ExplorationSessionsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get endedAt => $composableBuilder(
    column: $table.endedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get walkDistanceM => $composableBuilder(
    column: $table.walkDistanceM,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get walkDurationS => $composableBuilder(
    column: $table.walkDurationS,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get steps => $composableBuilder(
    column: $table.steps,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get newCells => $composableBuilder(
    column: $table.newCells,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dongGains => $composableBuilder(
    column: $table.dongGains,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pinCount => $composableBuilder(
    column: $table.pinCount,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnFilters(column),
  );

  Expression<bool> sessionRoutesRefs(
    Expression<bool> Function($$SessionRoutesTableFilterComposer f) f,
  ) {
    final $$SessionRoutesTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sessionRoutes,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SessionRoutesTableFilterComposer(
            $db: $db,
            $table: $db.sessionRoutes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExplorationSessionsTableOrderingComposer
    extends Composer<_$AppDatabase, $ExplorationSessionsTable> {
  $$ExplorationSessionsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get source => $composableBuilder(
    column: $table.source,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get startedAt => $composableBuilder(
    column: $table.startedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get endedAt => $composableBuilder(
    column: $table.endedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get walkDistanceM => $composableBuilder(
    column: $table.walkDistanceM,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get walkDurationS => $composableBuilder(
    column: $table.walkDurationS,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get steps => $composableBuilder(
    column: $table.steps,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get newCells => $composableBuilder(
    column: $table.newCells,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dongGains => $composableBuilder(
    column: $table.dongGains,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pinCount => $composableBuilder(
    column: $table.pinCount,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get updatedAt => $composableBuilder(
    column: $table.updatedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ExplorationSessionsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ExplorationSessionsTable> {
  $$ExplorationSessionsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get source =>
      $composableBuilder(column: $table.source, builder: (column) => column);

  GeneratedColumn<int> get startedAt =>
      $composableBuilder(column: $table.startedAt, builder: (column) => column);

  GeneratedColumn<int> get endedAt =>
      $composableBuilder(column: $table.endedAt, builder: (column) => column);

  GeneratedColumn<double> get walkDistanceM => $composableBuilder(
    column: $table.walkDistanceM,
    builder: (column) => column,
  );

  GeneratedColumn<int> get walkDurationS => $composableBuilder(
    column: $table.walkDurationS,
    builder: (column) => column,
  );

  GeneratedColumn<int> get steps =>
      $composableBuilder(column: $table.steps, builder: (column) => column);

  GeneratedColumn<int> get newCells =>
      $composableBuilder(column: $table.newCells, builder: (column) => column);

  GeneratedColumn<String> get dongGains =>
      $composableBuilder(column: $table.dongGains, builder: (column) => column);

  GeneratedColumn<int> get pinCount =>
      $composableBuilder(column: $table.pinCount, builder: (column) => column);

  GeneratedColumn<int> get updatedAt =>
      $composableBuilder(column: $table.updatedAt, builder: (column) => column);

  Expression<T> sessionRoutesRefs<T extends Object>(
    Expression<T> Function($$SessionRoutesTableAnnotationComposer a) f,
  ) {
    final $$SessionRoutesTableAnnotationComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.id,
      referencedTable: $db.sessionRoutes,
      getReferencedColumn: (t) => t.sessionId,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$SessionRoutesTableAnnotationComposer(
            $db: $db,
            $table: $db.sessionRoutes,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return f(composer);
  }
}

class $$ExplorationSessionsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ExplorationSessionsTable,
          ExplorationSession,
          $$ExplorationSessionsTableFilterComposer,
          $$ExplorationSessionsTableOrderingComposer,
          $$ExplorationSessionsTableAnnotationComposer,
          $$ExplorationSessionsTableCreateCompanionBuilder,
          $$ExplorationSessionsTableUpdateCompanionBuilder,
          (ExplorationSession, $$ExplorationSessionsTableReferences),
          ExplorationSession,
          PrefetchHooks Function({bool sessionRoutesRefs})
        > {
  $$ExplorationSessionsTableTableManager(
    _$AppDatabase db,
    $ExplorationSessionsTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ExplorationSessionsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ExplorationSessionsTableOrderingComposer(
                $db: db,
                $table: table,
              ),
          createComputedFieldComposer: () =>
              $$ExplorationSessionsTableAnnotationComposer(
                $db: db,
                $table: table,
              ),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> source = const Value.absent(),
                Value<int> startedAt = const Value.absent(),
                Value<int?> endedAt = const Value.absent(),
                Value<double> walkDistanceM = const Value.absent(),
                Value<int> walkDurationS = const Value.absent(),
                Value<int> steps = const Value.absent(),
                Value<int> newCells = const Value.absent(),
                Value<String> dongGains = const Value.absent(),
                Value<int> pinCount = const Value.absent(),
                Value<int> updatedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ExplorationSessionsCompanion(
                id: id,
                source: source,
                startedAt: startedAt,
                endedAt: endedAt,
                walkDistanceM: walkDistanceM,
                walkDurationS: walkDurationS,
                steps: steps,
                newCells: newCells,
                dongGains: dongGains,
                pinCount: pinCount,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                Value<String> source = const Value.absent(),
                required int startedAt,
                Value<int?> endedAt = const Value.absent(),
                Value<double> walkDistanceM = const Value.absent(),
                Value<int> walkDurationS = const Value.absent(),
                Value<int> steps = const Value.absent(),
                Value<int> newCells = const Value.absent(),
                Value<String> dongGains = const Value.absent(),
                Value<int> pinCount = const Value.absent(),
                required int updatedAt,
                Value<int> rowid = const Value.absent(),
              }) => ExplorationSessionsCompanion.insert(
                id: id,
                source: source,
                startedAt: startedAt,
                endedAt: endedAt,
                walkDistanceM: walkDistanceM,
                walkDurationS: walkDurationS,
                steps: steps,
                newCells: newCells,
                dongGains: dongGains,
                pinCount: pinCount,
                updatedAt: updatedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$ExplorationSessionsTable, ExplorationSession>(
                    table,
                  ),
                  $$ExplorationSessionsTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionRoutesRefs = false}) {
            return PrefetchHooks(
              db: db,
              explicitlyWatchedTables: [
                if (sessionRoutesRefs) db.sessionRoutes,
              ],
              addJoins: null,
              getPrefetchedDataCallback: (items) async {
                return [
                  if (sessionRoutesRefs)
                    await $_getPrefetchedDataByColumns<
                      ExplorationSession,
                      $ExplorationSessionsTable,
                      SessionRoute,
                      $SessionRoutesTable
                    >(
                      currentTable: table,
                      referencedTable: $$ExplorationSessionsTableReferences
                          ._sessionRoutesRefsTable(db),
                      managerFromTypedResult: (p0) =>
                          $$ExplorationSessionsTableReferences(
                            db,
                            table,
                            p0,
                          ).sessionRoutesRefs,
                      currentColumn: 'id',
                      referencedColumn: 'session_id',
                      typedResults: items,
                    ),
                ];
              },
            );
          },
        ),
      );
}

typedef $$ExplorationSessionsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ExplorationSessionsTable,
      ExplorationSession,
      $$ExplorationSessionsTableFilterComposer,
      $$ExplorationSessionsTableOrderingComposer,
      $$ExplorationSessionsTableAnnotationComposer,
      $$ExplorationSessionsTableCreateCompanionBuilder,
      $$ExplorationSessionsTableUpdateCompanionBuilder,
      (ExplorationSession, $$ExplorationSessionsTableReferences),
      ExplorationSession,
      PrefetchHooks Function({bool sessionRoutesRefs})
    >;
typedef $$SessionRoutesTableCreateCompanionBuilder =
    SessionRoutesCompanion Function({
      required String sessionId,
      required String encodedPoints,
      Value<int> rowid,
    });
typedef $$SessionRoutesTableUpdateCompanionBuilder =
    SessionRoutesCompanion Function({
      Value<String> sessionId,
      Value<String> encodedPoints,
      Value<int> rowid,
    });

final class $$SessionRoutesTableReferences
    extends BaseReferences<_$AppDatabase, $SessionRoutesTable, SessionRoute> {
  $$SessionRoutesTableReferences(
    super.$_db,
    super.$_table,
    super.$_typedResult,
  );

  static $ExplorationSessionsTable _sessionIdTable(_$AppDatabase db) => db
      .explorationSessions
      .createAlias('session_route__session_id__exploration_session__id');

  $$ExplorationSessionsTableProcessedTableManager get sessionId {
    final $_column = $_itemColumn<String>('session_id')!;

    final manager = $$ExplorationSessionsTableTableManager(
      $_db,
      $_db.explorationSessions,
    ).filter((f) => f.id.sqlEquals($_column));
    final item = $_typedResult.readTableOrNull(_sessionIdTable($_db));
    if (item == null) return manager;
    return ProcessedTableManager(
      manager.$state.copyWith(prefetchedData: [item]),
    );
  }
}

class $$SessionRoutesTableFilterComposer
    extends Composer<_$AppDatabase, $SessionRoutesTable> {
  $$SessionRoutesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get encodedPoints => $composableBuilder(
    column: $table.encodedPoints,
    builder: (column) => ColumnFilters(column),
  );

  $$ExplorationSessionsTableFilterComposer get sessionId {
    final $$ExplorationSessionsTableFilterComposer composer = $composerBuilder(
      composer: this,
      getCurrentColumn: (t) => t.sessionId,
      referencedTable: $db.explorationSessions,
      getReferencedColumn: (t) => t.id,
      builder:
          (
            joinBuilder, {
            $addJoinBuilderToRootComposer,
            $removeJoinBuilderFromRootComposer,
          }) => $$ExplorationSessionsTableFilterComposer(
            $db: $db,
            $table: $db.explorationSessions,
            $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
            joinBuilder: joinBuilder,
            $removeJoinBuilderFromRootComposer:
                $removeJoinBuilderFromRootComposer,
          ),
    );
    return composer;
  }
}

class $$SessionRoutesTableOrderingComposer
    extends Composer<_$AppDatabase, $SessionRoutesTable> {
  $$SessionRoutesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get encodedPoints => $composableBuilder(
    column: $table.encodedPoints,
    builder: (column) => ColumnOrderings(column),
  );

  $$ExplorationSessionsTableOrderingComposer get sessionId {
    final $$ExplorationSessionsTableOrderingComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.sessionId,
          referencedTable: $db.explorationSessions,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ExplorationSessionsTableOrderingComposer(
                $db: $db,
                $table: $db.explorationSessions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$SessionRoutesTableAnnotationComposer
    extends Composer<_$AppDatabase, $SessionRoutesTable> {
  $$SessionRoutesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get encodedPoints => $composableBuilder(
    column: $table.encodedPoints,
    builder: (column) => column,
  );

  $$ExplorationSessionsTableAnnotationComposer get sessionId {
    final $$ExplorationSessionsTableAnnotationComposer composer =
        $composerBuilder(
          composer: this,
          getCurrentColumn: (t) => t.sessionId,
          referencedTable: $db.explorationSessions,
          getReferencedColumn: (t) => t.id,
          builder:
              (
                joinBuilder, {
                $addJoinBuilderToRootComposer,
                $removeJoinBuilderFromRootComposer,
              }) => $$ExplorationSessionsTableAnnotationComposer(
                $db: $db,
                $table: $db.explorationSessions,
                $addJoinBuilderToRootComposer: $addJoinBuilderToRootComposer,
                joinBuilder: joinBuilder,
                $removeJoinBuilderFromRootComposer:
                    $removeJoinBuilderFromRootComposer,
              ),
        );
    return composer;
  }
}

class $$SessionRoutesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SessionRoutesTable,
          SessionRoute,
          $$SessionRoutesTableFilterComposer,
          $$SessionRoutesTableOrderingComposer,
          $$SessionRoutesTableAnnotationComposer,
          $$SessionRoutesTableCreateCompanionBuilder,
          $$SessionRoutesTableUpdateCompanionBuilder,
          (SessionRoute, $$SessionRoutesTableReferences),
          SessionRoute,
          PrefetchHooks Function({bool sessionId})
        > {
  $$SessionRoutesTableTableManager(_$AppDatabase db, $SessionRoutesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SessionRoutesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SessionRoutesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SessionRoutesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> sessionId = const Value.absent(),
                Value<String> encodedPoints = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => SessionRoutesCompanion(
                sessionId: sessionId,
                encodedPoints: encodedPoints,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String sessionId,
                required String encodedPoints,
                Value<int> rowid = const Value.absent(),
              }) => SessionRoutesCompanion.insert(
                sessionId: sessionId,
                encodedPoints: encodedPoints,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SessionRoutesTable, SessionRoute>(table),
                  $$SessionRoutesTableReferences(db, table, e),
                ),
              )
              .toList(),
          prefetchHooksCallback: ({sessionId = false}) {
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
                    if (sessionId) {
                      state = state.withJoin(
                        currentTable: table,
                        currentColumn: table.sessionId,
                        referencedTable: $$SessionRoutesTableReferences
                            ._sessionIdTable(db),
                        referencedColumn: $$SessionRoutesTableReferences
                            ._sessionIdTable(db)
                            .id,
                      ) as T;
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

typedef $$SessionRoutesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SessionRoutesTable,
      SessionRoute,
      $$SessionRoutesTableFilterComposer,
      $$SessionRoutesTableOrderingComposer,
      $$SessionRoutesTableAnnotationComposer,
      $$SessionRoutesTableCreateCompanionBuilder,
      $$SessionRoutesTableUpdateCompanionBuilder,
      (SessionRoute, $$SessionRoutesTableReferences),
      SessionRoute,
      PrefetchHooks Function({bool sessionId})
    >;
typedef $$SettingsTableCreateCompanionBuilder = SettingsCompanion Function({
  required String key,
  required String value,
  Value<int> rowid,
});
typedef $$SettingsTableUpdateCompanionBuilder = SettingsCompanion Function({
  Value<String> key,
  Value<String> value,
  Value<int> rowid,
});

class $$SettingsTableFilterComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );
}

class $$SettingsTableOrderingComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$SettingsTableAnnotationComposer
    extends Composer<_$AppDatabase, $SettingsTable> {
  $$SettingsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);
}

class $$SettingsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $SettingsTable,
          Setting,
          $$SettingsTableFilterComposer,
          $$SettingsTableOrderingComposer,
          $$SettingsTableAnnotationComposer,
          $$SettingsTableCreateCompanionBuilder,
          $$SettingsTableUpdateCompanionBuilder,
          (Setting, BaseReferences<_$AppDatabase, $SettingsTable, Setting>),
          Setting,
          PrefetchHooks Function()
        > {
  $$SettingsTableTableManager(_$AppDatabase db, $SettingsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$SettingsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$SettingsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$SettingsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<String> key = const Value.absent(),
            Value<String> value = const Value.absent(),
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion(key: key, value: value, rowid: rowid),
          createCompanionCallback: ({
            required String key,
            required String value,
            Value<int> rowid = const Value.absent(),
          }) => SettingsCompanion.insert(key: key, value: value, rowid: rowid),
          withReferenceMapper: (p0) => p0
              .map(
                (e) => (
                  e.readTable<$SettingsTable, Setting>(table),
                  BaseReferences<_$AppDatabase, $SettingsTable, Setting>(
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

typedef $$SettingsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $SettingsTable,
      Setting,
      $$SettingsTableFilterComposer,
      $$SettingsTableOrderingComposer,
      $$SettingsTableAnnotationComposer,
      $$SettingsTableCreateCompanionBuilder,
      $$SettingsTableUpdateCompanionBuilder,
      (Setting, BaseReferences<_$AppDatabase, $SettingsTable, Setting>),
      Setting,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$VisitedCellsTableTableManager get visitedCells =>
      $$VisitedCellsTableTableManager(_db, _db.visitedCells);
  $$PassedCellsTableTableManager get passedCells =>
      $$PassedCellsTableTableManager(_db, _db.passedCells);
  $$PinsTableTableManager get pins => $$PinsTableTableManager(_db, _db.pins);
  $$TrackPointsTableTableManager get trackPoints =>
      $$TrackPointsTableTableManager(_db, _db.trackPoints);
  $$ExplorationSessionsTableTableManager get explorationSessions =>
      $$ExplorationSessionsTableTableManager(_db, _db.explorationSessions);
  $$SessionRoutesTableTableManager get sessionRoutes =>
      $$SessionRoutesTableTableManager(_db, _db.sessionRoutes);
  $$SettingsTableTableManager get settings =>
      $$SettingsTableTableManager(_db, _db.settings);
}
