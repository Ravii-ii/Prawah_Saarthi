enum UserRole {
  fieldWorker('Field Worker', 'worker'),
  crewLeader('Crew Leader', 'crew_leader'),
  inspector('Inspector', 'inspector'),
  supervisor('Supervisor', 'supervisor');

  const UserRole(this.label, this.assignmentRole);

  final String label;
  final String assignmentRole;

  static UserRole? fromTrustedClaim(String? claim) {
    final normalized = claim
        ?.trim()
        .toLowerCase()
        .replaceAll('_', ' ')
        .replaceAll('-', ' ');

    return switch (normalized) {
      'field worker' || 'worker' => UserRole.fieldWorker,
      'crew leader' => UserRole.crewLeader,
      'inspector' => UserRole.inspector,
      'supervisor' ||
      'dispatcher' ||
      'supervisor / dispatcher' => UserRole.supervisor,
      _ => null,
    };
  }
}
