enum SkipSwipeDirection {
  left,
  up,
  both;

  bool get allowsLeft =>
      this == SkipSwipeDirection.left || this == SkipSwipeDirection.both;

  bool get allowsUp =>
      this == SkipSwipeDirection.up || this == SkipSwipeDirection.both;

  String get label {
    switch (this) {
      case SkipSwipeDirection.left:
        return 'Nach links';
      case SkipSwipeDirection.up:
        return 'Nach oben';
      case SkipSwipeDirection.both:
        return 'Beides';
    }
  }

  static SkipSwipeDirection fromStorage(
    String? value, {
    bool legacySwipeLeftToSkip = false,
  }) {
    switch (value) {
      case 'left':
        return SkipSwipeDirection.left;
      case 'up':
        return SkipSwipeDirection.up;
      case 'both':
        return SkipSwipeDirection.both;
      default:
        return legacySwipeLeftToSkip
            ? SkipSwipeDirection.both
            : SkipSwipeDirection.up;
    }
  }
}
