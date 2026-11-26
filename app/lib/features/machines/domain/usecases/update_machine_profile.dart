import '../../../pairing/domain/validators/ip_address_validator.dart';
import '../entities/machine_profile.dart';
import '../repositories/machine_repository.dart';

class UpdateMachineProfile {
  const UpdateMachineProfile(this._repository);

  final MachineRepository _repository;

  Future<MachineProfile> call(MachineProfile profile) async {
    final host = normalizeIpAddress(profile.host);
    if (!isValidIpAddress(host)) {
      throw const FormatException('Informe um endereço IP válido.');
    }
    final updatedProfile = profile.copyWith(host: host);
    await _repository.updateProfile(updatedProfile);
    return updatedProfile;
  }
}
