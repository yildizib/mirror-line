class AccountDeviceAssociation {
  const AccountDeviceAssociation(this.email, this.userId, this.deviceId);
  final String email;
  final String userId;
  final String deviceId;
}

abstract interface class AccountDeviceAssociationStore {
  Future<AccountDeviceAssociation?> read();
  Future<void> write(AccountDeviceAssociation association);
  Future<void> clear();
}
