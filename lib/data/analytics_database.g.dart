// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'analytics_database.dart';

// ignore_for_file: type=lint
class $AnalyticsEventsTable extends AnalyticsEvents
    with TableInfo<$AnalyticsEventsTable, AnalyticsEvent> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AnalyticsEventsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<int> id = GeneratedColumn<int>(
      'id', aliasedName, false,
      hasAutoIncrement: true,
      type: DriftSqlType.int,
      requiredDuringInsert: false,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('PRIMARY KEY AUTOINCREMENT'));
  static const VerificationMeta _eventTypeMeta =
      const VerificationMeta('eventType');
  @override
  late final GeneratedColumn<String> eventType = GeneratedColumn<String>(
      'event_type', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _timestampMeta =
      const VerificationMeta('timestamp');
  @override
  late final GeneratedColumn<DateTime> timestamp = GeneratedColumn<DateTime>(
      'timestamp', aliasedName, false,
      type: DriftSqlType.dateTime, requiredDuringInsert: true);
  static const VerificationMeta _txSignatureMeta =
      const VerificationMeta('txSignature');
  @override
  late final GeneratedColumn<String> txSignature = GeneratedColumn<String>(
      'tx_signature', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _tokenSymbolMeta =
      const VerificationMeta('tokenSymbol');
  @override
  late final GeneratedColumn<String> tokenSymbol = GeneratedColumn<String>(
      'token_symbol', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _tokenMintMeta =
      const VerificationMeta('tokenMint');
  @override
  late final GeneratedColumn<String> tokenMint = GeneratedColumn<String>(
      'token_mint', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _amountMeta = const VerificationMeta('amount');
  @override
  late final GeneratedColumn<double> amount = GeneratedColumn<double>(
      'amount', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _amountUsdMeta =
      const VerificationMeta('amountUsd');
  @override
  late final GeneratedColumn<double> amountUsd = GeneratedColumn<double>(
      'amount_usd', aliasedName, false,
      type: DriftSqlType.double, requiredDuringInsert: true);
  static const VerificationMeta _senderMeta = const VerificationMeta('sender');
  @override
  late final GeneratedColumn<String> sender = GeneratedColumn<String>(
      'sender', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _recipientMeta =
      const VerificationMeta('recipient');
  @override
  late final GeneratedColumn<String> recipient = GeneratedColumn<String>(
      'recipient', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _networkMeta =
      const VerificationMeta('network');
  @override
  late final GeneratedColumn<String> network = GeneratedColumn<String>(
      'network', aliasedName, false,
      type: DriftSqlType.string, requiredDuringInsert: true);
  static const VerificationMeta _isPrivateMeta =
      const VerificationMeta('isPrivate');
  @override
  late final GeneratedColumn<bool> isPrivate = GeneratedColumn<bool>(
      'is_private', aliasedName, false,
      type: DriftSqlType.bool,
      requiredDuringInsert: true,
      defaultConstraints:
          GeneratedColumn.constraintIsAlways('CHECK ("is_private" IN (0, 1))'));
  static const VerificationMeta _walletAddressMeta =
      const VerificationMeta('walletAddress');
  @override
  late final GeneratedColumn<String> walletAddress = GeneratedColumn<String>(
      'wallet_address', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  static const VerificationMeta _metadataMeta =
      const VerificationMeta('metadata');
  @override
  late final GeneratedColumn<String> metadata = GeneratedColumn<String>(
      'metadata', aliasedName, true,
      type: DriftSqlType.string, requiredDuringInsert: false);
  @override
  List<GeneratedColumn> get $columns => [
        id,
        eventType,
        timestamp,
        txSignature,
        tokenSymbol,
        tokenMint,
        amount,
        amountUsd,
        sender,
        recipient,
        network,
        isPrivate,
        walletAddress,
        metadata
      ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'analytics_events';
  @override
  VerificationContext validateIntegrity(Insertable<AnalyticsEvent> instance,
      {bool isInserting = false}) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    }
    if (data.containsKey('event_type')) {
      context.handle(_eventTypeMeta,
          eventType.isAcceptableOrUnknown(data['event_type']!, _eventTypeMeta));
    } else if (isInserting) {
      context.missing(_eventTypeMeta);
    }
    if (data.containsKey('timestamp')) {
      context.handle(_timestampMeta,
          timestamp.isAcceptableOrUnknown(data['timestamp']!, _timestampMeta));
    } else if (isInserting) {
      context.missing(_timestampMeta);
    }
    if (data.containsKey('tx_signature')) {
      context.handle(
          _txSignatureMeta,
          txSignature.isAcceptableOrUnknown(
              data['tx_signature']!, _txSignatureMeta));
    }
    if (data.containsKey('token_symbol')) {
      context.handle(
          _tokenSymbolMeta,
          tokenSymbol.isAcceptableOrUnknown(
              data['token_symbol']!, _tokenSymbolMeta));
    } else if (isInserting) {
      context.missing(_tokenSymbolMeta);
    }
    if (data.containsKey('token_mint')) {
      context.handle(_tokenMintMeta,
          tokenMint.isAcceptableOrUnknown(data['token_mint']!, _tokenMintMeta));
    } else if (isInserting) {
      context.missing(_tokenMintMeta);
    }
    if (data.containsKey('amount')) {
      context.handle(_amountMeta,
          amount.isAcceptableOrUnknown(data['amount']!, _amountMeta));
    } else if (isInserting) {
      context.missing(_amountMeta);
    }
    if (data.containsKey('amount_usd')) {
      context.handle(_amountUsdMeta,
          amountUsd.isAcceptableOrUnknown(data['amount_usd']!, _amountUsdMeta));
    } else if (isInserting) {
      context.missing(_amountUsdMeta);
    }
    if (data.containsKey('sender')) {
      context.handle(_senderMeta,
          sender.isAcceptableOrUnknown(data['sender']!, _senderMeta));
    }
    if (data.containsKey('recipient')) {
      context.handle(_recipientMeta,
          recipient.isAcceptableOrUnknown(data['recipient']!, _recipientMeta));
    }
    if (data.containsKey('network')) {
      context.handle(_networkMeta,
          network.isAcceptableOrUnknown(data['network']!, _networkMeta));
    } else if (isInserting) {
      context.missing(_networkMeta);
    }
    if (data.containsKey('is_private')) {
      context.handle(_isPrivateMeta,
          isPrivate.isAcceptableOrUnknown(data['is_private']!, _isPrivateMeta));
    } else if (isInserting) {
      context.missing(_isPrivateMeta);
    }
    if (data.containsKey('wallet_address')) {
      context.handle(
          _walletAddressMeta,
          walletAddress.isAcceptableOrUnknown(
              data['wallet_address']!, _walletAddressMeta));
    }
    if (data.containsKey('metadata')) {
      context.handle(_metadataMeta,
          metadata.isAcceptableOrUnknown(data['metadata']!, _metadataMeta));
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  AnalyticsEvent map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AnalyticsEvent(
      id: attachedDatabase.typeMapping
          .read(DriftSqlType.int, data['${effectivePrefix}id'])!,
      eventType: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}event_type'])!,
      timestamp: attachedDatabase.typeMapping
          .read(DriftSqlType.dateTime, data['${effectivePrefix}timestamp'])!,
      txSignature: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}tx_signature']),
      tokenSymbol: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}token_symbol'])!,
      tokenMint: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}token_mint'])!,
      amount: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}amount'])!,
      amountUsd: attachedDatabase.typeMapping
          .read(DriftSqlType.double, data['${effectivePrefix}amount_usd'])!,
      sender: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}sender']),
      recipient: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}recipient']),
      network: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}network'])!,
      isPrivate: attachedDatabase.typeMapping
          .read(DriftSqlType.bool, data['${effectivePrefix}is_private'])!,
      walletAddress: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}wallet_address']),
      metadata: attachedDatabase.typeMapping
          .read(DriftSqlType.string, data['${effectivePrefix}metadata']),
    );
  }

  @override
  $AnalyticsEventsTable createAlias(String alias) {
    return $AnalyticsEventsTable(attachedDatabase, alias);
  }
}

class AnalyticsEvent extends DataClass implements Insertable<AnalyticsEvent> {
  final int id;
  final String eventType;
  final DateTime timestamp;
  final String? txSignature;
  final String tokenSymbol;
  final String tokenMint;
  final double amount;
  final double amountUsd;
  final String? sender;
  final String? recipient;
  final String network;
  final bool isPrivate;
  final String? walletAddress;
  final String? metadata;
  const AnalyticsEvent(
      {required this.id,
      required this.eventType,
      required this.timestamp,
      this.txSignature,
      required this.tokenSymbol,
      required this.tokenMint,
      required this.amount,
      required this.amountUsd,
      this.sender,
      this.recipient,
      required this.network,
      required this.isPrivate,
      this.walletAddress,
      this.metadata});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<int>(id);
    map['event_type'] = Variable<String>(eventType);
    map['timestamp'] = Variable<DateTime>(timestamp);
    if (!nullToAbsent || txSignature != null) {
      map['tx_signature'] = Variable<String>(txSignature);
    }
    map['token_symbol'] = Variable<String>(tokenSymbol);
    map['token_mint'] = Variable<String>(tokenMint);
    map['amount'] = Variable<double>(amount);
    map['amount_usd'] = Variable<double>(amountUsd);
    if (!nullToAbsent || sender != null) {
      map['sender'] = Variable<String>(sender);
    }
    if (!nullToAbsent || recipient != null) {
      map['recipient'] = Variable<String>(recipient);
    }
    map['network'] = Variable<String>(network);
    map['is_private'] = Variable<bool>(isPrivate);
    if (!nullToAbsent || walletAddress != null) {
      map['wallet_address'] = Variable<String>(walletAddress);
    }
    if (!nullToAbsent || metadata != null) {
      map['metadata'] = Variable<String>(metadata);
    }
    return map;
  }

  AnalyticsEventsCompanion toCompanion(bool nullToAbsent) {
    return AnalyticsEventsCompanion(
      id: Value(id),
      eventType: Value(eventType),
      timestamp: Value(timestamp),
      txSignature: txSignature == null && nullToAbsent
          ? const Value.absent()
          : Value(txSignature),
      tokenSymbol: Value(tokenSymbol),
      tokenMint: Value(tokenMint),
      amount: Value(amount),
      amountUsd: Value(amountUsd),
      sender:
          sender == null && nullToAbsent ? const Value.absent() : Value(sender),
      recipient: recipient == null && nullToAbsent
          ? const Value.absent()
          : Value(recipient),
      network: Value(network),
      isPrivate: Value(isPrivate),
      walletAddress: walletAddress == null && nullToAbsent
          ? const Value.absent()
          : Value(walletAddress),
      metadata: metadata == null && nullToAbsent
          ? const Value.absent()
          : Value(metadata),
    );
  }

  factory AnalyticsEvent.fromJson(Map<String, dynamic> json,
      {ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AnalyticsEvent(
      id: serializer.fromJson<int>(json['id']),
      eventType: serializer.fromJson<String>(json['eventType']),
      timestamp: serializer.fromJson<DateTime>(json['timestamp']),
      txSignature: serializer.fromJson<String?>(json['txSignature']),
      tokenSymbol: serializer.fromJson<String>(json['tokenSymbol']),
      tokenMint: serializer.fromJson<String>(json['tokenMint']),
      amount: serializer.fromJson<double>(json['amount']),
      amountUsd: serializer.fromJson<double>(json['amountUsd']),
      sender: serializer.fromJson<String?>(json['sender']),
      recipient: serializer.fromJson<String?>(json['recipient']),
      network: serializer.fromJson<String>(json['network']),
      isPrivate: serializer.fromJson<bool>(json['isPrivate']),
      walletAddress: serializer.fromJson<String?>(json['walletAddress']),
      metadata: serializer.fromJson<String?>(json['metadata']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<int>(id),
      'eventType': serializer.toJson<String>(eventType),
      'timestamp': serializer.toJson<DateTime>(timestamp),
      'txSignature': serializer.toJson<String?>(txSignature),
      'tokenSymbol': serializer.toJson<String>(tokenSymbol),
      'tokenMint': serializer.toJson<String>(tokenMint),
      'amount': serializer.toJson<double>(amount),
      'amountUsd': serializer.toJson<double>(amountUsd),
      'sender': serializer.toJson<String?>(sender),
      'recipient': serializer.toJson<String?>(recipient),
      'network': serializer.toJson<String>(network),
      'isPrivate': serializer.toJson<bool>(isPrivate),
      'walletAddress': serializer.toJson<String?>(walletAddress),
      'metadata': serializer.toJson<String?>(metadata),
    };
  }

  AnalyticsEvent copyWith(
          {int? id,
          String? eventType,
          DateTime? timestamp,
          Value<String?> txSignature = const Value.absent(),
          String? tokenSymbol,
          String? tokenMint,
          double? amount,
          double? amountUsd,
          Value<String?> sender = const Value.absent(),
          Value<String?> recipient = const Value.absent(),
          String? network,
          bool? isPrivate,
          Value<String?> walletAddress = const Value.absent(),
          Value<String?> metadata = const Value.absent()}) =>
      AnalyticsEvent(
        id: id ?? this.id,
        eventType: eventType ?? this.eventType,
        timestamp: timestamp ?? this.timestamp,
        txSignature: txSignature.present ? txSignature.value : this.txSignature,
        tokenSymbol: tokenSymbol ?? this.tokenSymbol,
        tokenMint: tokenMint ?? this.tokenMint,
        amount: amount ?? this.amount,
        amountUsd: amountUsd ?? this.amountUsd,
        sender: sender.present ? sender.value : this.sender,
        recipient: recipient.present ? recipient.value : this.recipient,
        network: network ?? this.network,
        isPrivate: isPrivate ?? this.isPrivate,
        walletAddress:
            walletAddress.present ? walletAddress.value : this.walletAddress,
        metadata: metadata.present ? metadata.value : this.metadata,
      );
  AnalyticsEvent copyWithCompanion(AnalyticsEventsCompanion data) {
    return AnalyticsEvent(
      id: data.id.present ? data.id.value : this.id,
      eventType: data.eventType.present ? data.eventType.value : this.eventType,
      timestamp: data.timestamp.present ? data.timestamp.value : this.timestamp,
      txSignature:
          data.txSignature.present ? data.txSignature.value : this.txSignature,
      tokenSymbol:
          data.tokenSymbol.present ? data.tokenSymbol.value : this.tokenSymbol,
      tokenMint: data.tokenMint.present ? data.tokenMint.value : this.tokenMint,
      amount: data.amount.present ? data.amount.value : this.amount,
      amountUsd: data.amountUsd.present ? data.amountUsd.value : this.amountUsd,
      sender: data.sender.present ? data.sender.value : this.sender,
      recipient: data.recipient.present ? data.recipient.value : this.recipient,
      network: data.network.present ? data.network.value : this.network,
      isPrivate: data.isPrivate.present ? data.isPrivate.value : this.isPrivate,
      walletAddress: data.walletAddress.present
          ? data.walletAddress.value
          : this.walletAddress,
      metadata: data.metadata.present ? data.metadata.value : this.metadata,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AnalyticsEvent(')
          ..write('id: $id, ')
          ..write('eventType: $eventType, ')
          ..write('timestamp: $timestamp, ')
          ..write('txSignature: $txSignature, ')
          ..write('tokenSymbol: $tokenSymbol, ')
          ..write('tokenMint: $tokenMint, ')
          ..write('amount: $amount, ')
          ..write('amountUsd: $amountUsd, ')
          ..write('sender: $sender, ')
          ..write('recipient: $recipient, ')
          ..write('network: $network, ')
          ..write('isPrivate: $isPrivate, ')
          ..write('walletAddress: $walletAddress, ')
          ..write('metadata: $metadata')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
      id,
      eventType,
      timestamp,
      txSignature,
      tokenSymbol,
      tokenMint,
      amount,
      amountUsd,
      sender,
      recipient,
      network,
      isPrivate,
      walletAddress,
      metadata);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AnalyticsEvent &&
          other.id == this.id &&
          other.eventType == this.eventType &&
          other.timestamp == this.timestamp &&
          other.txSignature == this.txSignature &&
          other.tokenSymbol == this.tokenSymbol &&
          other.tokenMint == this.tokenMint &&
          other.amount == this.amount &&
          other.amountUsd == this.amountUsd &&
          other.sender == this.sender &&
          other.recipient == this.recipient &&
          other.network == this.network &&
          other.isPrivate == this.isPrivate &&
          other.walletAddress == this.walletAddress &&
          other.metadata == this.metadata);
}

class AnalyticsEventsCompanion extends UpdateCompanion<AnalyticsEvent> {
  final Value<int> id;
  final Value<String> eventType;
  final Value<DateTime> timestamp;
  final Value<String?> txSignature;
  final Value<String> tokenSymbol;
  final Value<String> tokenMint;
  final Value<double> amount;
  final Value<double> amountUsd;
  final Value<String?> sender;
  final Value<String?> recipient;
  final Value<String> network;
  final Value<bool> isPrivate;
  final Value<String?> walletAddress;
  final Value<String?> metadata;
  const AnalyticsEventsCompanion({
    this.id = const Value.absent(),
    this.eventType = const Value.absent(),
    this.timestamp = const Value.absent(),
    this.txSignature = const Value.absent(),
    this.tokenSymbol = const Value.absent(),
    this.tokenMint = const Value.absent(),
    this.amount = const Value.absent(),
    this.amountUsd = const Value.absent(),
    this.sender = const Value.absent(),
    this.recipient = const Value.absent(),
    this.network = const Value.absent(),
    this.isPrivate = const Value.absent(),
    this.walletAddress = const Value.absent(),
    this.metadata = const Value.absent(),
  });
  AnalyticsEventsCompanion.insert({
    this.id = const Value.absent(),
    required String eventType,
    required DateTime timestamp,
    this.txSignature = const Value.absent(),
    required String tokenSymbol,
    required String tokenMint,
    required double amount,
    required double amountUsd,
    this.sender = const Value.absent(),
    this.recipient = const Value.absent(),
    required String network,
    required bool isPrivate,
    this.walletAddress = const Value.absent(),
    this.metadata = const Value.absent(),
  })  : eventType = Value(eventType),
        timestamp = Value(timestamp),
        tokenSymbol = Value(tokenSymbol),
        tokenMint = Value(tokenMint),
        amount = Value(amount),
        amountUsd = Value(amountUsd),
        network = Value(network),
        isPrivate = Value(isPrivate);
  static Insertable<AnalyticsEvent> custom({
    Expression<int>? id,
    Expression<String>? eventType,
    Expression<DateTime>? timestamp,
    Expression<String>? txSignature,
    Expression<String>? tokenSymbol,
    Expression<String>? tokenMint,
    Expression<double>? amount,
    Expression<double>? amountUsd,
    Expression<String>? sender,
    Expression<String>? recipient,
    Expression<String>? network,
    Expression<bool>? isPrivate,
    Expression<String>? walletAddress,
    Expression<String>? metadata,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (eventType != null) 'event_type': eventType,
      if (timestamp != null) 'timestamp': timestamp,
      if (txSignature != null) 'tx_signature': txSignature,
      if (tokenSymbol != null) 'token_symbol': tokenSymbol,
      if (tokenMint != null) 'token_mint': tokenMint,
      if (amount != null) 'amount': amount,
      if (amountUsd != null) 'amount_usd': amountUsd,
      if (sender != null) 'sender': sender,
      if (recipient != null) 'recipient': recipient,
      if (network != null) 'network': network,
      if (isPrivate != null) 'is_private': isPrivate,
      if (walletAddress != null) 'wallet_address': walletAddress,
      if (metadata != null) 'metadata': metadata,
    });
  }

  AnalyticsEventsCompanion copyWith(
      {Value<int>? id,
      Value<String>? eventType,
      Value<DateTime>? timestamp,
      Value<String?>? txSignature,
      Value<String>? tokenSymbol,
      Value<String>? tokenMint,
      Value<double>? amount,
      Value<double>? amountUsd,
      Value<String?>? sender,
      Value<String?>? recipient,
      Value<String>? network,
      Value<bool>? isPrivate,
      Value<String?>? walletAddress,
      Value<String?>? metadata}) {
    return AnalyticsEventsCompanion(
      id: id ?? this.id,
      eventType: eventType ?? this.eventType,
      timestamp: timestamp ?? this.timestamp,
      txSignature: txSignature ?? this.txSignature,
      tokenSymbol: tokenSymbol ?? this.tokenSymbol,
      tokenMint: tokenMint ?? this.tokenMint,
      amount: amount ?? this.amount,
      amountUsd: amountUsd ?? this.amountUsd,
      sender: sender ?? this.sender,
      recipient: recipient ?? this.recipient,
      network: network ?? this.network,
      isPrivate: isPrivate ?? this.isPrivate,
      walletAddress: walletAddress ?? this.walletAddress,
      metadata: metadata ?? this.metadata,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<int>(id.value);
    }
    if (eventType.present) {
      map['event_type'] = Variable<String>(eventType.value);
    }
    if (timestamp.present) {
      map['timestamp'] = Variable<DateTime>(timestamp.value);
    }
    if (txSignature.present) {
      map['tx_signature'] = Variable<String>(txSignature.value);
    }
    if (tokenSymbol.present) {
      map['token_symbol'] = Variable<String>(tokenSymbol.value);
    }
    if (tokenMint.present) {
      map['token_mint'] = Variable<String>(tokenMint.value);
    }
    if (amount.present) {
      map['amount'] = Variable<double>(amount.value);
    }
    if (amountUsd.present) {
      map['amount_usd'] = Variable<double>(amountUsd.value);
    }
    if (sender.present) {
      map['sender'] = Variable<String>(sender.value);
    }
    if (recipient.present) {
      map['recipient'] = Variable<String>(recipient.value);
    }
    if (network.present) {
      map['network'] = Variable<String>(network.value);
    }
    if (isPrivate.present) {
      map['is_private'] = Variable<bool>(isPrivate.value);
    }
    if (walletAddress.present) {
      map['wallet_address'] = Variable<String>(walletAddress.value);
    }
    if (metadata.present) {
      map['metadata'] = Variable<String>(metadata.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AnalyticsEventsCompanion(')
          ..write('id: $id, ')
          ..write('eventType: $eventType, ')
          ..write('timestamp: $timestamp, ')
          ..write('txSignature: $txSignature, ')
          ..write('tokenSymbol: $tokenSymbol, ')
          ..write('tokenMint: $tokenMint, ')
          ..write('amount: $amount, ')
          ..write('amountUsd: $amountUsd, ')
          ..write('sender: $sender, ')
          ..write('recipient: $recipient, ')
          ..write('network: $network, ')
          ..write('isPrivate: $isPrivate, ')
          ..write('walletAddress: $walletAddress, ')
          ..write('metadata: $metadata')
          ..write(')'))
        .toString();
  }
}

abstract class _$AnalyticsDatabase extends GeneratedDatabase {
  _$AnalyticsDatabase(QueryExecutor e) : super(e);
  $AnalyticsDatabaseManager get managers => $AnalyticsDatabaseManager(this);
  late final $AnalyticsEventsTable analyticsEvents =
      $AnalyticsEventsTable(this);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [analyticsEvents];
}

typedef $$AnalyticsEventsTableCreateCompanionBuilder = AnalyticsEventsCompanion
    Function({
  Value<int> id,
  required String eventType,
  required DateTime timestamp,
  Value<String?> txSignature,
  required String tokenSymbol,
  required String tokenMint,
  required double amount,
  required double amountUsd,
  Value<String?> sender,
  Value<String?> recipient,
  required String network,
  required bool isPrivate,
  Value<String?> walletAddress,
  Value<String?> metadata,
});
typedef $$AnalyticsEventsTableUpdateCompanionBuilder = AnalyticsEventsCompanion
    Function({
  Value<int> id,
  Value<String> eventType,
  Value<DateTime> timestamp,
  Value<String?> txSignature,
  Value<String> tokenSymbol,
  Value<String> tokenMint,
  Value<double> amount,
  Value<double> amountUsd,
  Value<String?> sender,
  Value<String?> recipient,
  Value<String> network,
  Value<bool> isPrivate,
  Value<String?> walletAddress,
  Value<String?> metadata,
});

class $$AnalyticsEventsTableFilterComposer
    extends Composer<_$AnalyticsDatabase, $AnalyticsEventsTable> {
  $$AnalyticsEventsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get eventType => $composableBuilder(
      column: $table.eventType, builder: (column) => ColumnFilters(column));

  ColumnFilters<DateTime> get timestamp => $composableBuilder(
      column: $table.timestamp, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get txSignature => $composableBuilder(
      column: $table.txSignature, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tokenSymbol => $composableBuilder(
      column: $table.tokenSymbol, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get tokenMint => $composableBuilder(
      column: $table.tokenMint, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get amount => $composableBuilder(
      column: $table.amount, builder: (column) => ColumnFilters(column));

  ColumnFilters<double> get amountUsd => $composableBuilder(
      column: $table.amountUsd, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get sender => $composableBuilder(
      column: $table.sender, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get recipient => $composableBuilder(
      column: $table.recipient, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get network => $composableBuilder(
      column: $table.network, builder: (column) => ColumnFilters(column));

  ColumnFilters<bool> get isPrivate => $composableBuilder(
      column: $table.isPrivate, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get walletAddress => $composableBuilder(
      column: $table.walletAddress, builder: (column) => ColumnFilters(column));

  ColumnFilters<String> get metadata => $composableBuilder(
      column: $table.metadata, builder: (column) => ColumnFilters(column));
}

class $$AnalyticsEventsTableOrderingComposer
    extends Composer<_$AnalyticsDatabase, $AnalyticsEventsTable> {
  $$AnalyticsEventsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<int> get id => $composableBuilder(
      column: $table.id, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get eventType => $composableBuilder(
      column: $table.eventType, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<DateTime> get timestamp => $composableBuilder(
      column: $table.timestamp, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get txSignature => $composableBuilder(
      column: $table.txSignature, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tokenSymbol => $composableBuilder(
      column: $table.tokenSymbol, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get tokenMint => $composableBuilder(
      column: $table.tokenMint, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get amount => $composableBuilder(
      column: $table.amount, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<double> get amountUsd => $composableBuilder(
      column: $table.amountUsd, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get sender => $composableBuilder(
      column: $table.sender, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get recipient => $composableBuilder(
      column: $table.recipient, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get network => $composableBuilder(
      column: $table.network, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<bool> get isPrivate => $composableBuilder(
      column: $table.isPrivate, builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get walletAddress => $composableBuilder(
      column: $table.walletAddress,
      builder: (column) => ColumnOrderings(column));

  ColumnOrderings<String> get metadata => $composableBuilder(
      column: $table.metadata, builder: (column) => ColumnOrderings(column));
}

class $$AnalyticsEventsTableAnnotationComposer
    extends Composer<_$AnalyticsDatabase, $AnalyticsEventsTable> {
  $$AnalyticsEventsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<int> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get eventType =>
      $composableBuilder(column: $table.eventType, builder: (column) => column);

  GeneratedColumn<DateTime> get timestamp =>
      $composableBuilder(column: $table.timestamp, builder: (column) => column);

  GeneratedColumn<String> get txSignature => $composableBuilder(
      column: $table.txSignature, builder: (column) => column);

  GeneratedColumn<String> get tokenSymbol => $composableBuilder(
      column: $table.tokenSymbol, builder: (column) => column);

  GeneratedColumn<String> get tokenMint =>
      $composableBuilder(column: $table.tokenMint, builder: (column) => column);

  GeneratedColumn<double> get amount =>
      $composableBuilder(column: $table.amount, builder: (column) => column);

  GeneratedColumn<double> get amountUsd =>
      $composableBuilder(column: $table.amountUsd, builder: (column) => column);

  GeneratedColumn<String> get sender =>
      $composableBuilder(column: $table.sender, builder: (column) => column);

  GeneratedColumn<String> get recipient =>
      $composableBuilder(column: $table.recipient, builder: (column) => column);

  GeneratedColumn<String> get network =>
      $composableBuilder(column: $table.network, builder: (column) => column);

  GeneratedColumn<bool> get isPrivate =>
      $composableBuilder(column: $table.isPrivate, builder: (column) => column);

  GeneratedColumn<String> get walletAddress => $composableBuilder(
      column: $table.walletAddress, builder: (column) => column);

  GeneratedColumn<String> get metadata =>
      $composableBuilder(column: $table.metadata, builder: (column) => column);
}

class $$AnalyticsEventsTableTableManager extends RootTableManager<
    _$AnalyticsDatabase,
    $AnalyticsEventsTable,
    AnalyticsEvent,
    $$AnalyticsEventsTableFilterComposer,
    $$AnalyticsEventsTableOrderingComposer,
    $$AnalyticsEventsTableAnnotationComposer,
    $$AnalyticsEventsTableCreateCompanionBuilder,
    $$AnalyticsEventsTableUpdateCompanionBuilder,
    (
      AnalyticsEvent,
      BaseReferences<_$AnalyticsDatabase, $AnalyticsEventsTable, AnalyticsEvent>
    ),
    AnalyticsEvent,
    PrefetchHooks Function()> {
  $$AnalyticsEventsTableTableManager(
      _$AnalyticsDatabase db, $AnalyticsEventsTable table)
      : super(TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AnalyticsEventsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AnalyticsEventsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AnalyticsEventsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback: ({
            Value<int> id = const Value.absent(),
            Value<String> eventType = const Value.absent(),
            Value<DateTime> timestamp = const Value.absent(),
            Value<String?> txSignature = const Value.absent(),
            Value<String> tokenSymbol = const Value.absent(),
            Value<String> tokenMint = const Value.absent(),
            Value<double> amount = const Value.absent(),
            Value<double> amountUsd = const Value.absent(),
            Value<String?> sender = const Value.absent(),
            Value<String?> recipient = const Value.absent(),
            Value<String> network = const Value.absent(),
            Value<bool> isPrivate = const Value.absent(),
            Value<String?> walletAddress = const Value.absent(),
            Value<String?> metadata = const Value.absent(),
          }) =>
              AnalyticsEventsCompanion(
            id: id,
            eventType: eventType,
            timestamp: timestamp,
            txSignature: txSignature,
            tokenSymbol: tokenSymbol,
            tokenMint: tokenMint,
            amount: amount,
            amountUsd: amountUsd,
            sender: sender,
            recipient: recipient,
            network: network,
            isPrivate: isPrivate,
            walletAddress: walletAddress,
            metadata: metadata,
          ),
          createCompanionCallback: ({
            Value<int> id = const Value.absent(),
            required String eventType,
            required DateTime timestamp,
            Value<String?> txSignature = const Value.absent(),
            required String tokenSymbol,
            required String tokenMint,
            required double amount,
            required double amountUsd,
            Value<String?> sender = const Value.absent(),
            Value<String?> recipient = const Value.absent(),
            required String network,
            required bool isPrivate,
            Value<String?> walletAddress = const Value.absent(),
            Value<String?> metadata = const Value.absent(),
          }) =>
              AnalyticsEventsCompanion.insert(
            id: id,
            eventType: eventType,
            timestamp: timestamp,
            txSignature: txSignature,
            tokenSymbol: tokenSymbol,
            tokenMint: tokenMint,
            amount: amount,
            amountUsd: amountUsd,
            sender: sender,
            recipient: recipient,
            network: network,
            isPrivate: isPrivate,
            walletAddress: walletAddress,
            metadata: metadata,
          ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ));
}

typedef $$AnalyticsEventsTableProcessedTableManager = ProcessedTableManager<
    _$AnalyticsDatabase,
    $AnalyticsEventsTable,
    AnalyticsEvent,
    $$AnalyticsEventsTableFilterComposer,
    $$AnalyticsEventsTableOrderingComposer,
    $$AnalyticsEventsTableAnnotationComposer,
    $$AnalyticsEventsTableCreateCompanionBuilder,
    $$AnalyticsEventsTableUpdateCompanionBuilder,
    (
      AnalyticsEvent,
      BaseReferences<_$AnalyticsDatabase, $AnalyticsEventsTable, AnalyticsEvent>
    ),
    AnalyticsEvent,
    PrefetchHooks Function()>;

class $AnalyticsDatabaseManager {
  final _$AnalyticsDatabase _db;
  $AnalyticsDatabaseManager(this._db);
  $$AnalyticsEventsTableTableManager get analyticsEvents =>
      $$AnalyticsEventsTableTableManager(_db, _db.analyticsEvents);
}
