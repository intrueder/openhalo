/// Tells the result of work that was given up from the result of current work.
///
/// Take a [token] when the work starts and check [isCurrent] after every await; [advance] gives
/// up all work started so far.
class Generation {
  int _value = 0;

  int get token => _value;

  bool isCurrent(int token) => token == _value;

  void advance() => _value++;
}
