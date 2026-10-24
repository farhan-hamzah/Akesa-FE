class HospitalData {
  final String id;
  final String name;
  final String address;
  final String status;
  final String? phone;
  final String? email;
  final String? registrationNumber;
  final String? createdAt;

  HospitalData({
    required this.id,
    required this.name,
    required this.address,
    required this.status,
    this.phone,
    this.email,
    this.registrationNumber,
    this.createdAt,
  });

  factory HospitalData.fromJson(Map<String, dynamic> json) {
    return HospitalData(
      id: '${json['id'] ?? ''}',
      name: '${json['name'] ?? 'Rumah Sakit'}',
      address: '${json['address'] ?? ''}',
      status: '${json['status'] ?? 'ACTIVE'}',
      phone: json['phone']?.toString(),
      email: json['email']?.toString(),
      registrationNumber:
          (json['registrationNumber'] ?? json['registration_number'])?.toString(),
      createdAt:
          (json['createdAt'] ?? json['created_at'])?.toString(),
    );
  }
}
