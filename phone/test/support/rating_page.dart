/// The parts of a page of odebractelefon.pl that the app reads.
String ratingPage({
  int good = 0,
  int neutral = 0,
  int bad = 0,
  String kind = 'Telemarketer',
  List<String> badNear = const [],
  List<String> goodNear = const [],
}) {
  String near(String number, String mark) =>
      '<li><a class="t-$mark" href="/numer-telefonu/$number">$number</a></li>';
  return '''
<p><b>${good + neutral + bad} ocen</b> · najczęściej <b>$kind</b> (7×)</p>
<ul class="leg">
  <li class="t-pos">$good pozytywnych</li>
  <li class="t-neu">$neutral neutralnych</li>
  <li class="t-neg">$bad negatywnych</li>
</ul>
<ul class="nums similarNumbers">
  ${badNear.map((n) => near(n, 'neg')).join('\n  ')}
  ${goodNear.map((n) => near(n, 'pos')).join('\n  ')}
</ul>''';
}
