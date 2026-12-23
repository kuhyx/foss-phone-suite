import 'package:timezone/timezone.dart' as tz;

/// A place and the time zone it keeps.
class City {
  const new(this.name, this.zone);

  /// Reads what [stored] wrote.
  factory parse(String stored) {
    final [name, zone] = stored.split('|');
    return City(name, zone);
  }

  /// `America/Argentina/Buenos_Aires` is Buenos Aires.
  factory ofZone(String zone) => City(zone.split('/').last.replaceAll('_', ' '), zone);

  final String name;
  final String zone;

  String get stored => '$name|$zone';

  /// `America`, `Europe`; the first part of the zone.
  String get region => zone.split('/').first;

  Duration offsetAt(DateTime now) => tz.TZDateTime.from(now, tz.getLocation(zone)).timeZoneOffset;

  /// The time on a clock there.
  DateTime timeAt(DateTime now) => tz.TZDateTime.from(now, tz.getLocation(zone));
}

/// `Today, 6 h behind`: how a clock at offset [there] differs from one at [here].
String differenceText({required Duration there, required Duration here, required DateTime now}) {
  final utc = now.toUtc();
  final (a, b) = (utc.add(there), utc.add(here));
  final days = DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(b.year, b.month, b.day)).inDays;
  final day = switch (days) {
    0 => 'Today',
    1 => 'Tomorrow',
    _ => 'Yesterday',
  };
  final gap = (there - here).abs();
  if (gap == Duration.zero) return '$day, same time';
  final minutes = gap.inMinutes % 60;
  final length = [if (gap.inHours > 0) '${gap.inHours} h', if (minutes > 0) '$minutes min'].join(' ');
  return '$day, $length ${there > here ? 'ahead' : 'behind'}';
}

/// Every city there is, by name: one for each time zone and [_more].
List<City> allCities() => [
  for (final zone in tz.timeZoneDatabase.locations.keys)
    if (zone.contains('/') && !zone.startsWith('Etc/')) City.ofZone(zone),
  for (final MapEntry(key: zone, value: names) in _more.entries)
    for (final name in names) City(name, zone),
  const City('UTC', 'Etc/UTC'),
]..sort((a, b) => a.name.compareTo(b.name));

/// Large cities that share the zone of another one.
const _more = {
  'Africa/Cairo': ['Alexandria'],
  'Africa/Johannesburg': ['Cape Town', 'Durban', 'Pretoria'],
  'Africa/Lagos': ['Abuja', 'Kinshasa', 'Luanda'],
  'Africa/Abidjan': ['Accra', 'Dakar', 'Reykjavik'],
  'Africa/Nairobi': ['Addis Ababa', 'Dar es Salaam', 'Kampala', 'Mogadishu'],
  'Africa/Maputo': ['Harare', 'Lusaka', 'Kigali'],
  'America/Chicago': ['Austin', 'Dallas', 'Houston', 'Minneapolis', 'New Orleans', 'San Antonio'],
  'America/Denver': ['Salt Lake City', 'Albuquerque'],
  'America/Los_Angeles': ['Las Vegas', 'Portland', 'San Diego', 'San Francisco', 'San Jose', 'Seattle'],
  'America/New_York': ['Atlanta', 'Boston', 'Miami', 'Orlando', 'Philadelphia', 'Washington DC'],
  'America/Toronto': ['Montreal', 'Ottawa', 'Quebec', 'Nassau'],
  'America/Edmonton': ['Calgary'],
  'America/Sao_Paulo': ['Brasilia', 'Rio de Janeiro'],
  'America/Bogota': ['Medellin'],
  'America/Guayaquil': ['Quito'],
  'Asia/Shanghai': ['Beijing', 'Chongqing', 'Guangzhou', 'Shenzhen'],
  'Asia/Kolkata': ['Bengaluru', 'Chennai', 'Delhi', 'Hyderabad', 'Mumbai'],
  'Asia/Tokyo': ['Kyoto', 'Osaka', 'Sapporo'],
  'Asia/Seoul': ['Busan'],
  'Asia/Singapore': ['Kuala Lumpur'],
  'Asia/Dubai': ['Abu Dhabi', 'Muscat'],
  'Asia/Riyadh': ['Aden', 'Kuwait City', 'Mecca'],
  'Asia/Qatar': ['Bahrain', 'Doha'],
  'Asia/Bangkok': ['Hanoi', 'Phnom Penh', 'Phuket', 'Vientiane'],
  'Asia/Karachi': ['Islamabad', 'Lahore'],
  'Asia/Jerusalem': ['Tel Aviv'],
  'Asia/Makassar': ['Bali'],
  'Atlantic/Canary': ['Las Palmas', 'Tenerife'],
  'Australia/Sydney': ['Canberra'],
  'Europe/Belgrade': ['Ljubljana', 'Podgorica', 'Sarajevo', 'Skopje', 'Zagreb'],
  'Europe/Berlin': ['Copenhagen', 'Frankfurt', 'Hamburg', 'Munich', 'Oslo', 'Stockholm'],
  'Europe/Brussels': ['Amsterdam', 'Luxembourg', 'Rotterdam'],
  'Europe/Istanbul': ['Ankara', 'Antalya'],
  'Europe/Kyiv': ['Lviv', 'Odesa'],
  'Europe/London': ['Belfast', 'Edinburgh', 'Glasgow', 'Manchester'],
  'Europe/Madrid': ['Barcelona', 'Valencia'],
  'Europe/Moscow': ['Saint Petersburg'],
  'Europe/Paris': ['Lyon', 'Marseille', 'Monaco', 'Nice'],
  'Europe/Prague': ['Bratislava', 'Brno'],
  'Europe/Rome': ['Milan', 'Naples', 'Vatican', 'Venice'],
  'Europe/Warsaw': ['Gdansk', 'Katowice', 'Krakow', 'Lodz', 'Poznan', 'Szczecin', 'Wroclaw'],
  'Europe/Zurich': ['Basel', 'Bern', 'Geneva'],
  'Pacific/Auckland': ['Christchurch', 'Wellington'],
};
