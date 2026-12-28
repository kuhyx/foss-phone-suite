// Package relay hands messages to Google Messages on the same phone.
//
// Android has no way for another app to send RCS. Google Messages does let a
// paired "web client" send through it, and this package is such a client: it
// talks to Google Messages the way messages.google.com does, over Google's
// server. Everything between the two is encrypted with the keys of the pairing.
//
// It is built with gomobile, so exported names use only the types that knows.
package relay

import (
	"context"
	"encoding/json"
	"sync"
	"time"

	"github.com/rs/zerolog"
	"go.mau.fi/mautrix-gmessages/pkg/libgm"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/events"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/gmproto"
	"go.mau.fi/util/exhttp"
)

// Listener hears what happens without being asked for. Calls come from any
// thread and must return quickly.
type Listener interface {
	// OnSession gives the pairing to store, "" when it has ended.
	OnSession(session string)
	// OnState gives one of the State constants.
	OnState(state string)
}

const (
	// StatePaired: the code was scanned.
	StatePaired = "paired"
	// StateUnpaired: Google Messages does not know this app any more.
	StateUnpaired = "unpaired"
	// StateSilent: Google Messages does not answer.
	StateSilent = "silent"
	// StateBack: Google Messages answers again.
	StateBack = "back"
)

// client is the part of libgm.Client that the relay uses.
type client interface {
	StartLogin(ctx context.Context) (string, error)
	RefreshPhoneRelay() (string, error)
	Connect(ctx context.Context) error
	Disconnect()
	Unpair(ctx context.Context) error
	IsLoggedIn() bool
	CurrentSessionID() string
	ListConversations(ctx context.Context, req *gmproto.ListConversationsRequest) (*gmproto.ListConversationsResponse, error)
	GetOrCreateConversation(ctx context.Context, req *gmproto.GetOrCreateConversationRequest) (*gmproto.GetOrCreateConversationResponse, error)
	FetchMessages(ctx context.Context, conversationID string, count int64, cursor *gmproto.Cursor) (*gmproto.ListMessagesResponse, error)
	UploadMedia(ctx context.Context, data []byte, fileName, mime string) (*gmproto.MediaContent, error)
	SendMessage(ctx context.Context, payload *gmproto.SendMessageRequest) (*gmproto.SendMessageResponse, error)
	MarkRead(ctx context.Context, conversationID, messageID string) error
	DeleteMessage(ctx context.Context, messageID string) (*gmproto.DeleteMessageResponse, error)
	DeleteConversation(ctx context.Context, conversationID, phone string) error
}

// Relay is one pairing with Google Messages.
type Relay struct {
	listener Listener
	auth     *libgm.AuthData
	client   client

	lock      sync.Mutex
	connected bool
	pairing   bool
	// readyWait is how long a request waits for the connection to be set up.
	readyWait time.Duration
}

// Open continues a stored pairing, or prepares a new one when session is "".
func Open(session string, listener Listener) (*Relay, error) {
	auth := libgm.NewAuthData()
	if session != "" {
		auth = &libgm.AuthData{}
		if err := json.Unmarshal([]byte(session), auth); err != nil {
			return nil, failure(codeUnpaired, "The stored link is damaged. Link Google Messages again", err)
		}
	}
	made := libgm.NewClient(auth, nil, zerolog.Nop(), exhttp.SensibleClientSettings)
	r := &Relay{listener: listener, auth: auth, client: made, readyWait: 15 * time.Second}
	made.SetEventHandler(r.onEvent)
	return r, nil
}

// Paired tells whether Google Messages has accepted this app.
func (r *Relay) Paired() bool { return r.client.IsLoggedIn() }

// Pair returns the text of the QR code to scan with Google Messages. A code
// lasts about half a minute; call it again for the next one.
func (r *Relay) Pair() (string, error) {
	r.lock.Lock()
	defer r.lock.Unlock()
	if r.client.IsLoggedIn() {
		return "", failure(codeFailed, "This app is linked already", nil)
	}
	var code string
	var err error
	if r.pairing {
		code, err = r.client.RefreshPhoneRelay()
	} else {
		code, err = r.client.StartLogin(context.Background())
	}
	if err != nil {
		return "", notSent(err)
	}
	r.pairing = true
	return code, nil
}

// Connect starts listening for answers. It does nothing when connected.
func (r *Relay) Connect() error {
	r.lock.Lock()
	defer r.lock.Unlock()
	if !r.client.IsLoggedIn() {
		return failure(codeUnpaired, "Link Google Messages first", nil)
	}
	if r.connected {
		return nil
	}
	if err := r.client.Connect(context.Background()); err != nil {
		return notSent(err)
	}
	r.connected = true
	return nil
}

// Disconnect stops listening, also for the scan of a code. Connect or Pair
// continue later.
func (r *Relay) Disconnect() {
	r.lock.Lock()
	defer r.lock.Unlock()
	r.client.Disconnect()
	r.connected = false
	r.pairing = false
}

// Unpair ends the pairing on both sides.
func (r *Relay) Unpair() error {
	err := r.client.Unpair(context.Background())
	r.Disconnect()
	r.listener.OnSession("")
	if err != nil {
		return notSent(err)
	}
	return nil
}

func (r *Relay) onEvent(event any) {
	switch event := event.(type) {
	case *events.PairSuccessful:
		// The library connects by itself right after this.
		r.lock.Lock()
		r.connected = true
		r.pairing = false
		r.lock.Unlock()
		r.save()
		r.listener.OnState(StatePaired)
	case *events.AuthTokenRefreshed:
		// While a code is on screen there is nothing worth storing yet.
		if r.client.IsLoggedIn() {
			r.save()
		}
	case *gmproto.RevokePairData:
		r.ended()
	case *events.ListenFatalError:
		if isUnpaired(event.Error) {
			r.ended()
			return
		}
		r.lock.Lock()
		r.connected = false
		r.lock.Unlock()
		r.listener.OnState(StateSilent)
	case *events.PhoneNotResponding:
		r.listener.OnState(StateSilent)
	case *events.PhoneRespondingAgain:
		r.listener.OnState(StateBack)
	}
}

func (r *Relay) save() {
	if stored, err := json.Marshal(r.auth); err == nil {
		r.listener.OnSession(string(stored))
	}
}

func (r *Relay) ended() {
	r.lock.Lock()
	r.connected = false
	r.lock.Unlock()
	r.listener.OnSession("")
	r.listener.OnState(StateUnpaired)
}

// ready connects and waits until Google Messages has been told about it.
func (r *Relay) ready() error {
	if err := r.Connect(); err != nil {
		return err
	}
	for waited := time.Duration(0); r.client.CurrentSessionID() == ""; waited += 50 * time.Millisecond {
		if waited >= r.readyWait {
			return failure(codeOffline, "Google Messages cannot be reached. Check the internet connection", nil)
		}
		time.Sleep(50 * time.Millisecond)
	}
	return nil
}
