class ApiException implements Exception {
  const ApiException(this.message, {this.statusCode, this.code});

  const ApiException.network([this.message = 'Could not reach the server. Check your connection.'])
      : statusCode = null,
        code = 'network';

  final String message;
  final int? statusCode;
  final String? code;

  bool get isNetwork => code == 'network';

  @override
  String toString() => message;
}

/// Turns any error into something presentable in a snackbar.
String describeError(Object error) =>
    error is ApiException ? error.message : 'Something went wrong. Please try again.';
