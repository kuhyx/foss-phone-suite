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
	// StateUnpaired: Google Messages does not know this app any more.
	StateUnpaired = "unpaired"
	// StateSilent: Google Messages does not answer.
	StateSilent = "silent"
	// StateBack: Google Messages answers again.
	StateBack = "back"
)

// client is the part of libgm.Client that the relay uses.
type client interface {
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
	// readyWait is how long a request waits for the connection to be set up.
	readyWait time.Duration

	// saving guards over: a link that has ended is never stored again, since the
	// session holds the user's Google login. It may be taken while lock is held.
	saving sync.Mutex
	over   bool
}

// Open continues a stored pairing. When session is "" there is none, and only
// Paired is of use.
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

// Disconnect stops listening. Connect continues later.
func (r *Relay) Disconnect() {
	r.lock.Lock()
	defer r.lock.Unlock()
	r.client.Disconnect()
	r.connected = false
}

// Unpair ends the pairing on both sides.
func (r *Relay) Unpair() error {
	// Being connected also renews a key that is too old to say goodbye with.
	err := r.ready()
	if err == nil {
		err = r.client.Unpair(context.Background())
	}
	r.Disconnect()
	r.forget()
	if err != nil {
		return notSent(err)
	}
	return nil
}

func (r *Relay) onEvent(event any) {
	switch event := event.(type) {
	case *events.AuthTokenRefreshed, *events.CookiesUpdated:
		r.save()
	case *gmproto.RevokePairData, *events.GaiaLoggedOut:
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
	r.saving.Lock()
	defer r.saving.Unlock()
	if r.over {
		return
	}
	if stored, err := json.Marshal(r.auth); err == nil {
		r.listener.OnSession(string(stored))
	}
}

func (r *Relay) forget() {
	r.saving.Lock()
	defer r.saving.Unlock()
	if r.over {
		return
	}
	r.over = true
	r.listener.OnSession("")
}

func (r *Relay) ended() {
	r.lock.Lock()
	r.connected = false
	r.lock.Unlock()
	r.forget()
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
