package relay

// People are the phone numbers of a conversation, without the user's own.
type People struct{ numbers []string }

// NewPeople starts an empty list.
func NewPeople() *People { return &People{} }

// Add puts one more number on the list.
func (p *People) Add(number string) { p.numbers = append(p.numbers, number) }

type file struct {
	name, mime string
	data       []byte
}

// Message is what Send takes.
type Message struct {
	Text  string
	files []file
}

// NewMessage starts a message with a text, which may be "".
func NewMessage(text string) *Message { return &Message{Text: text} }

// AddFile attaches a picture or another file.
func (m *Message) AddFile(data []byte, name, mime string) {
	// gomobile lends the bytes only for the time of the call.
	m.files = append(m.files, file{name: name, mime: mime, data: append([]byte(nil), data...)})
}
