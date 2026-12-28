import 'package:suite_phone/contacts/fold.dart';

/// How far a message got. The order matters: of a message sent to several
/// people one by one, the worst state is shown.
enum MessageState { received, delivered, sent, undelivered, sending, failed }

/// Where an announced MMS is.
enum DownloadState { waiting, running, failed, gone }

/// A picture or another file of an MMS.
class Attachment {
  const new({required this.uri, required this.type, required this.name});

  final String uri;
  final String type;
  final String name;

  bool get isPicture => type.startsWith('image/');
}

/// One stored row of a message. A text to a group has one for each person.
class Copy {
  const new(this.uri, this.number, this.state, {this.error = 0});

  final String uri;
  final String number;
  final MessageState state;

  /// Android's reason for a failure, 0 when there is none.
  final int error;
}

/// A message as a bubble shows it.
class Message {
  const new({
    required this.copies,
    required this.threadId,
    required this.date,
    required this.text,
    this.subject = '',
    this.attachments = const [],
    this.download,
    this.isMms = false,
    this.isRcs = false,
    this.unread = false,
    this.simId,
    this.sentDate,
    this.expires,
    this.size = 0,
  });

  final List<Copy> copies;
  final int threadId;
  final DateTime date;
  final String text;
  final String subject;
  final List<Attachment> attachments;

  /// Not null while the message is only announced.
  final DownloadState? download;

  /// How Android stores it, also when it is a chat message.
  final bool isMms;

  /// Google Messages sent or received it as a chat message.
  final bool isRcs;
  final bool unread;
  final int? simId;

  /// When the other side sent it, if known.
  final DateTime? sentDate;
  final DateTime? expires;

  /// In bytes, 0 when not known.
  final int size;

  String get id => copies.first.uri;

  /// Who sent it, or whom it went to.
  String get number => copies.first.number;

  MessageState get state => copies
      .map((copy) => copy.state)
      .reduce((a, b) => a.index > b.index ? a : b);

  bool get mine => state != MessageState.received;

  int get error => copies
      .map((copy) => copy.error)
      .firstWhere((error) => error != 0, orElse: () => 0);

  Message mergedWith(Message other) => Message(
    copies: [...copies, ...other.copies],
    threadId: threadId,
    date: date,
    text: text,
    simId: simId,
  );
}

/// A conversation as the list shows it.
class Thread {
  const new({
    required this.id,
    required this.numbers,
    required this.date,
    this.snippet = '',
    this.unread = false,
    this.failed = false,
    this.count = 0,
  });

  final int id;

  /// Everyone in it except the user.
  final List<String> numbers;
  final DateTime date;
  final String snippet;
  final bool unread;

  /// It holds a message that was not sent.
  final bool failed;
  final int count;

  bool get isGroup => numbers.length > 1;
}

/// Names such as "InPost" can write but not be answered.
bool canAnswer(Iterable<String> numbers) =>
    numbers.isNotEmpty &&
    numbers.every(
      (number) =>
          !RegExp(r'\p{L}', unicode: true).hasMatch(number) &&
          digitsOf(number).isNotEmpty,
    );
