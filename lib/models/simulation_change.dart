class SimulationChange {
  final String address;
  final double change;
  final String formattedChange;
  final String? symbol;
  final bool isMe;

  SimulationChange(this.address, this.change, this.formattedChange, this.isMe,
      {this.symbol});

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SimulationChange &&
          runtimeType == other.runtimeType &&
          address == other.address &&
          change == other.change &&
          isMe == other.isMe;

  @override
  int get hashCode => address.hashCode ^ change.hashCode ^ isMe.hashCode;
}
