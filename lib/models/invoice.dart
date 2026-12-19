import 'package:hive/hive.dart';

/// Payment status of an invoice.
enum InvoiceStatus {
  unpaid,
  paid,
}

/// A single line item inside an [Invoice].
class InvoiceItem {
  final String name;
  final double quantity;
  final double unitPrice;

  const InvoiceItem({
    required this.name,
    required this.quantity,
    required this.unitPrice,
  });

  double get total => quantity * unitPrice;

  InvoiceItem copyWith({
    String? name,
    double? quantity,
    double? unitPrice,
  }) {
    return InvoiceItem(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unitPrice: unitPrice ?? this.unitPrice,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'name': name,
      'quantity': quantity,
      'unitPrice': unitPrice,
    };
  }

  factory InvoiceItem.fromMap(Map<String, dynamic> map) {
    return InvoiceItem(
      name: map['name']?.toString() ?? '',
      quantity: (map['quantity'] as num?)?.toDouble() ?? 1.0,
      unitPrice: (map['unitPrice'] as num?)?.toDouble() ?? 0.0,
    );
  }
}

/// Offline-first customer invoice record stored in Hive.
class Invoice extends HiveObject {
  final String id;
  final String invoiceNumber;
  final String customerName;
  final String? customerPhone;
  final String? customerAddress;
  final DateTime issueDate;
  final DateTime? dueDate;
  final List<InvoiceItem> items;
  final double discountValue;
  final bool isDiscountPercent;
  final double taxPercent;
  final String? notes;
  final InvoiceStatus status;
  final String bookId;
  final DateTime createdAt;
  final DateTime? paidAt;
  final String? linkedTransactionId;
  final String? linkedFollowUpId;

  Invoice({
    required this.id,
    required this.invoiceNumber,
    required this.customerName,
    this.customerPhone,
    this.customerAddress,
    required this.issueDate,
    this.dueDate,
    required this.items,
    this.discountValue = 0.0,
    this.isDiscountPercent = false,
    this.taxPercent = 0.0,
    this.notes,
    this.status = InvoiceStatus.unpaid,
    required this.bookId,
    required this.createdAt,
    this.paidAt,
    this.linkedTransactionId,
    this.linkedFollowUpId,
  });

  double get subtotal =>
      items.fold(0.0, (sum, item) => sum + item.total);

  double get discountAmount {
    if (discountValue <= 0 || subtotal <= 0) return 0.0;
    final raw = isDiscountPercent
        ? subtotal * (discountValue / 100.0)
        : discountValue;
    return raw.clamp(0.0, subtotal).toDouble();
  }

  double get taxableAmount => (subtotal - discountAmount).clamp(0.0, double.infinity).toDouble();

  double get taxAmount {
    if (taxPercent <= 0 || taxableAmount <= 0) return 0.0;
    return taxableAmount * (taxPercent / 100.0);
  }

  double get grandTotal => taxableAmount + taxAmount;

  bool get isPaid => status == InvoiceStatus.paid;

  bool get isOverdue {
    if (isPaid || dueDate == null) return false;
    final now = DateTime.now();
    final todayMidnight = DateTime(now.year, now.month, now.day);
    return dueDate!.isBefore(todayMidnight);
  }

  Invoice copyWith({
    String? id,
    String? invoiceNumber,
    String? customerName,
    String? customerPhone,
    String? customerAddress,
    DateTime? issueDate,
    DateTime? dueDate,
    bool clearDueDate = false,
    List<InvoiceItem>? items,
    double? discountValue,
    bool? isDiscountPercent,
    double? taxPercent,
    String? notes,
    InvoiceStatus? status,
    String? bookId,
    DateTime? createdAt,
    DateTime? paidAt,
    bool clearPaidAt = false,
    String? linkedTransactionId,
    bool clearLinkedTransactionId = false,
    String? linkedFollowUpId,
  }) {
    return Invoice(
      id: id ?? this.id,
      invoiceNumber: invoiceNumber ?? this.invoiceNumber,
      customerName: customerName ?? this.customerName,
      customerPhone: customerPhone ?? this.customerPhone,
      customerAddress: customerAddress ?? this.customerAddress,
      issueDate: issueDate ?? this.issueDate,
      dueDate: clearDueDate ? null : (dueDate ?? this.dueDate),
      items: items ?? this.items,
      discountValue: discountValue ?? this.discountValue,
      isDiscountPercent: isDiscountPercent ?? this.isDiscountPercent,
      taxPercent: taxPercent ?? this.taxPercent,
      notes: notes ?? this.notes,
      status: status ?? this.status,
      bookId: bookId ?? this.bookId,
      createdAt: createdAt ?? this.createdAt,
      paidAt: clearPaidAt ? null : (paidAt ?? this.paidAt),
      linkedTransactionId: clearLinkedTransactionId
          ? null
          : (linkedTransactionId ?? this.linkedTransactionId),
      linkedFollowUpId: linkedFollowUpId ?? this.linkedFollowUpId,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'invoiceNumber': invoiceNumber,
      'customerName': customerName,
      'customerPhone': customerPhone,
      'customerAddress': customerAddress,
      'issueDate': issueDate.toIso8601String(),
      'dueDate': dueDate?.toIso8601String(),
      'items': items.map((e) => e.toMap()).toList(),
      'discountValue': discountValue,
      'isDiscountPercent': isDiscountPercent,
      'taxPercent': taxPercent,
      'notes': notes,
      'status': status.index,
      'bookId': bookId,
      'createdAt': createdAt.toIso8601String(),
      'paidAt': paidAt?.toIso8601String(),
      'linkedTransactionId': linkedTransactionId,
      'linkedFollowUpId': linkedFollowUpId,
    };
  }

  factory Invoice.fromMap(Map<String, dynamic> map) {
    final rawItems = (map['items'] as List?) ?? const [];
    final items = rawItems
        .map((e) => InvoiceItem.fromMap(Map<String, dynamic>.from(e as Map)))
        .toList();

    final statusIdx = (map['status'] as num?)?.toInt() ?? 0;
    final safeStatus = (statusIdx >= 0 && statusIdx < InvoiceStatus.values.length)
        ? InvoiceStatus.values[statusIdx]
        : InvoiceStatus.unpaid;

    return Invoice(
      id: map['id']?.toString() ?? '',
      invoiceNumber: map['invoiceNumber']?.toString() ?? 'INV-0001',
      customerName: map['customerName']?.toString() ?? '',
      customerPhone: map['customerPhone'] as String?,
      customerAddress: map['customerAddress'] as String?,
      issueDate: DateTime.tryParse(map['issueDate']?.toString() ?? '') ??
          DateTime.now(),
      dueDate: map['dueDate'] != null
          ? DateTime.tryParse(map['dueDate'].toString())
          : null,
      items: items,
      discountValue: (map['discountValue'] as num?)?.toDouble() ?? 0.0,
      isDiscountPercent: map['isDiscountPercent'] as bool? ?? false,
      taxPercent: (map['taxPercent'] as num?)?.toDouble() ?? 0.0,
      notes: map['notes'] as String?,
      status: safeStatus,
      bookId: map['bookId']?.toString() ?? 'default-book',
      createdAt: DateTime.tryParse(map['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      paidAt: map['paidAt'] != null
          ? DateTime.tryParse(map['paidAt'].toString())
          : null,
      linkedTransactionId: map['linkedTransactionId'] as String?,
      linkedFollowUpId: map['linkedFollowUpId'] as String?,
    );
  }
}

/// Optional business header & footer defaults stamped onto generated invoices.
class BusinessProfile {
  final String businessName;
  final String phone;
  final String address;
  final String footerNote;
  final String invoicePrefix;

  const BusinessProfile({
    this.businessName = '',
    this.phone = '',
    this.address = '',
    this.footerNote = 'Thank you for your business!',
    this.invoicePrefix = 'INV',
  });

  bool get isConfigured =>
      businessName.trim().isNotEmpty ||
      phone.trim().isNotEmpty ||
      address.trim().isNotEmpty;

  BusinessProfile copyWith({
    String? businessName,
    String? phone,
    String? address,
    String? footerNote,
    String? invoicePrefix,
  }) {
    return BusinessProfile(
      businessName: businessName ?? this.businessName,
      phone: phone ?? this.phone,
      address: address ?? this.address,
      footerNote: footerNote ?? this.footerNote,
      invoicePrefix: invoicePrefix ?? this.invoicePrefix,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'businessName': businessName,
      'phone': phone,
      'address': address,
      'footerNote': footerNote,
      'invoicePrefix': invoicePrefix,
    };
  }

  factory BusinessProfile.fromMap(Map<String, dynamic> map) {
    final prefix = map['invoicePrefix']?.toString().trim() ?? '';
    return BusinessProfile(
      businessName: map['businessName']?.toString() ?? '',
      phone: map['phone']?.toString() ?? '',
      address: map['address']?.toString() ?? '',
      footerNote: map['footerNote']?.toString() ?? 'Thank you for your business!',
      invoicePrefix: prefix.isNotEmpty ? prefix : 'INV',
    );
  }
}

class InvoiceStatusAdapter extends TypeAdapter<InvoiceStatus> {
  @override
  final int typeId = 6;

  @override
  InvoiceStatus read(BinaryReader reader) {
    switch (reader.readByte()) {
      case 0:
        return InvoiceStatus.unpaid;
      case 1:
        return InvoiceStatus.paid;
      default:
        return InvoiceStatus.unpaid;
    }
  }

  @override
  void write(BinaryWriter writer, InvoiceStatus obj) {
    switch (obj) {
      case InvoiceStatus.unpaid:
        writer.writeByte(0);
        break;
      case InvoiceStatus.paid:
        writer.writeByte(1);
        break;
    }
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InvoiceStatusAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class InvoiceItemAdapter extends TypeAdapter<InvoiceItem> {
  @override
  final int typeId = 7;

  @override
  InvoiceItem read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    return InvoiceItem(
      name: fields[0] as String? ?? '',
      quantity: (fields[1] as num?)?.toDouble() ?? 1.0,
      unitPrice: (fields[2] as num?)?.toDouble() ?? 0.0,
    );
  }

  @override
  void write(BinaryWriter writer, InvoiceItem obj) {
    writer
      ..writeByte(3)
      ..writeByte(0)
      ..write(obj.name)
      ..writeByte(1)
      ..write(obj.quantity)
      ..writeByte(2)
      ..write(obj.unitPrice);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InvoiceItemAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}

class InvoiceAdapter extends TypeAdapter<Invoice> {
  @override
  final int typeId = 8;

  @override
  Invoice read(BinaryReader reader) {
    final numOfFields = reader.readByte();
    final fields = <int, dynamic>{
      for (int i = 0; i < numOfFields; i++) reader.readByte(): reader.read(),
    };
    final rawItems = (fields[7] as List?) ?? const [];
    return Invoice(
      id: fields[0] as String? ?? '',
      invoiceNumber: fields[1] as String? ?? 'INV-0001',
      customerName: fields[2] as String? ?? '',
      customerPhone: fields[3] as String?,
      customerAddress: fields[4] as String?,
      issueDate: fields[5] as DateTime? ?? DateTime.now(),
      dueDate: fields[6] as DateTime?,
      items: rawItems.whereType<InvoiceItem>().toList(),
      discountValue: (fields[8] as num?)?.toDouble() ?? 0.0,
      isDiscountPercent: fields[9] as bool? ?? false,
      taxPercent: (fields[10] as num?)?.toDouble() ?? 0.0,
      notes: fields[11] as String?,
      status: fields[12] as InvoiceStatus? ?? InvoiceStatus.unpaid,
      bookId: fields[13] as String? ?? 'default-book',
      createdAt: fields[14] as DateTime? ?? DateTime.now(),
      paidAt: fields[15] as DateTime?,
      linkedTransactionId: fields[16] as String?,
      linkedFollowUpId: fields[17] as String?,
    );
  }

  @override
  void write(BinaryWriter writer, Invoice obj) {
    writer
      ..writeByte(18)
      ..writeByte(0)
      ..write(obj.id)
      ..writeByte(1)
      ..write(obj.invoiceNumber)
      ..writeByte(2)
      ..write(obj.customerName)
      ..writeByte(3)
      ..write(obj.customerPhone)
      ..writeByte(4)
      ..write(obj.customerAddress)
      ..writeByte(5)
      ..write(obj.issueDate)
      ..writeByte(6)
      ..write(obj.dueDate)
      ..writeByte(7)
      ..write(obj.items)
      ..writeByte(8)
      ..write(obj.discountValue)
      ..writeByte(9)
      ..write(obj.isDiscountPercent)
      ..writeByte(10)
      ..write(obj.taxPercent)
      ..writeByte(11)
      ..write(obj.notes)
      ..writeByte(12)
      ..write(obj.status)
      ..writeByte(13)
      ..write(obj.bookId)
      ..writeByte(14)
      ..write(obj.createdAt)
      ..writeByte(15)
      ..write(obj.paidAt)
      ..writeByte(16)
      ..write(obj.linkedTransactionId)
      ..writeByte(17)
      ..write(obj.linkedFollowUpId);
  }

  @override
  int get hashCode => typeId.hashCode;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is InvoiceAdapter &&
          runtimeType == other.runtimeType &&
          typeId == other.typeId;
}
