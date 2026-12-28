package relay

import (
	"context"
	"errors"
	"net"
	"net/http"
	"net/url"
	"slices"
	"strings"
	"testing"

	"go.mau.fi/mautrix-gmessages/pkg/libgm"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/events"
	"go.mau.fi/mautrix-gmessages/pkg/libgm/gmproto"
)

type fake struct {
	calls         []string
	out           bool
	session       string
	conversations []*gmproto.Conversation
	messages      []*gmproto.Message
	created       []*gmproto.GetOrCreateConversationRequest
	sent          *gmproto.SendMessageRequest
	status        gmproto.SendMessageResponse_Status
	wantsRCS      bool
	listErr       error
	sendErr       error
}

func (f *fake) did(call string) { f.calls = append(f.calls, call) }

func (f *fake) StartLogin(context.Context) (string, error) { f.did("start"); return "first", nil }
func (f *fake) RefreshPhoneRelay() (string, error)         { f.did("refresh"); return "next", nil }
func (f *fake) Connect(context.Context) error              { f.did("connect"); return nil }
func (f *fake) Disconnect()                                { f.did("disconnect") }
func (f *fake) Unpair(context.Context) error               { f.did("unpair"); return nil }
func (f *fake) IsLoggedIn() bool                           { return !f.out }
func (f *fake) CurrentSessionID() string                   { return f.session }

func (f *fake) ListConversations(context.Context, *gmproto.ListConversationsRequest) (*gmproto.ListConversationsResponse, error) {
	return &gmproto.ListConversationsResponse{Conversations: f.conversations}, f.listErr
}

func (f *fake) GetOrCreateConversation(_ context.Context, request *gmproto.GetOrCreateConversationRequest) (*gmproto.GetOrCreateConversationResponse, error) {
	f.created = append(f.created, request)
	if f.wantsRCS && !request.GetCreateRCSGroup() {
		return &gmproto.GetOrCreateConversationResponse{Status: gmproto.GetOrCreateConversationResponse_CREATE_RCS}, nil
	}
	return &gmproto.GetOrCreateConversationResponse{Conversation: &gmproto.Conversation{ConversationID: "new"}}, nil
}

func (f *fake) FetchMessages(context.Context, string, int64, *gmproto.Cursor) (*gmproto.ListMessagesResponse, error) {
	return &gmproto.ListMessagesResponse{Messages: f.messages}, nil
}

func (f *fake) UploadMedia(_ context.Context, data []byte, name, mime string) (*gmproto.MediaContent, error) {
	return &gmproto.MediaContent{MediaName: name, MimeType: mime, Size: int64(len(data))}, nil
}

func (f *fake) SendMessage(_ context.Context, request *gmproto.SendMessageRequest) (*gmproto.SendMessageResponse, error) {
	f.sent = request
	return &gmproto.SendMessageResponse{Status: f.status}, f.sendErr
}

func (f *fake) MarkRead(_ context.Context, conversation, message string) error {
	f.did("read " + conversation + " " + message)
	return nil
}

func (f *fake) DeleteMessage(_ context.Context, id string) (*gmproto.DeleteMessageResponse, error) {
	f.did("delete " + id)
	return &gmproto.DeleteMessageResponse{Success: true}, nil
}

func (f *fake) DeleteConversation(_ context.Context, id, phone string) error {
	f.did("drop " + id + " " + phone)
	return nil
}

type heard struct{ sessions, states []string }

func (h *heard) OnSession(session string) { h.sessions = append(h.sessions, session) }
func (h *heard) OnState(state string)     { h.states = append(h.states, state) }

func relayWith(f *fake) (*Relay, *heard) {
	h := &heard{}
	if f.status == 0 {
		f.status = gmproto.SendMessageResponse_SUCCESS
	}
	return &Relay{listener: h, auth: libgm.NewAuthData(), client: f}, h
}

func chat(id string, at int64, numbers ...string) *gmproto.Conversation {
	made := &gmproto.Conversation{
		ConversationID: id, LastMessageTimestamp: at, LatestMessageID: "last-" + id, DefaultOutgoingID: "me",
		Participants: []*gmproto.Participant{{
			ID: &gmproto.SmallInfo{ParticipantID: "me", Number: "+48111222333"}, IsMe: true, IsVisible: true,
			SimPayload: &gmproto.SIMPayload{Two: 2, SIMNumber: 1},
		}},
	}
	for _, number := range numbers {
		made.Participants = append(made.Participants, &gmproto.Participant{ID: &gmproto.SmallInfo{Number: number}, IsVisible: true})
	}
	return made
}

func people(numbers ...string) *People {
	p := NewPeople()
	for _, number := range numbers {
		p.Add(number)
	}
	return p
}

func wantCode(t *testing.T, err error, code string) {
	t.Helper()
	if err == nil || !strings.HasPrefix(err.Error(), code+": ") {
		t.Fatalf("error %v, want code %s", err, code)
	}
}

func TestSendGoesToTheConversationWithExactlyThesePeople(t *testing.T) {
	f := &fake{session: "s", conversations: []*gmproto.Conversation{
		chat("group", 9, "+48600100200", "+48600100201"),
		chat("old", 1, "+48600100200"),
		chat("right", 5, "+48600100200"),
		chat("other", 8, "+48600100999"),
	}}
	r, _ := relayWith(f)
	message := NewMessage("hi")
	message.AddFile([]byte{1, 2}, "a.jpg", "image/jpeg")
	if err := r.Send(people("600 100 200"), message); err != nil {
		t.Fatal(err)
	}
	payload := f.sent.GetMessagePayload()
	if f.sent.GetConversationID() != "right" || payload.GetParticipantID() != "me" || f.sent.GetSIMPayload().GetSIMNumber() != 1 {
		t.Fatalf("sent %v", f.sent)
	}
	parts := payload.GetMessageInfo()
	if len(parts) != 2 || parts[0].GetMediaContent().GetSize() != 2 || parts[1].GetMessageContent().GetContent() != "hi" {
		t.Fatalf("parts %v", parts)
	}
	if f.created != nil {
		t.Fatal("made a conversation although there was one")
	}
}

func TestSendStartsAConversation(t *testing.T) {
	f := &fake{session: "s", wantsRCS: true}
	r, _ := relayWith(f)
	if err := r.Send(people("+48600100200", "+48600100201"), NewMessage("hi")); err != nil {
		t.Fatal(err)
	}
	if len(f.created) != 2 || len(f.created[1].GetNumbers()) != 2 || f.sent.GetConversationID() != "new" {
		t.Fatalf("created %v, sent %v", f.created, f.sent)
	}
}

func TestErrorsSayWhetherSomethingWasSent(t *testing.T) {
	forbidden := events.HTTPError{Resp: &http.Response{StatusCode: http.StatusForbidden}}
	broken := events.HTTPError{Resp: &http.Response{StatusCode: http.StatusBadGateway}}
	for name, test := range map[string]struct {
		fake fake
		code string
	}{
		"no internet":         {fake{session: "s", listErr: errors.New("dial")}, "offline"},
		"silent before":       {fake{session: "s", listErr: libgm.ErrPhoneNotResponding}, "offline"},
		"never set up":        {fake{}, "offline"},
		"not linked":          {fake{out: true}, "unpaired"},
		"link ended":          {fake{session: "s", listErr: forbidden}, "unpaired"},
		"no internet, late":   {fake{session: "s", sendErr: errors.New("dial")}, "offline"},
		"silent after":        {fake{session: "s", sendErr: libgm.ErrPhoneNotResponding}, "maybe_sent"},
		"server silent after": {fake{session: "s", sendErr: libgm.ErrNoServerResponse}, "maybe_sent"},
		"server broke":        {fake{session: "s", sendErr: broken}, "maybe_sent"},
		"not the default app": {fake{session: "s", status: gmproto.SendMessageResponse_FAILURE_4}, "not_default"},
		"refused":             {fake{session: "s", status: gmproto.SendMessageResponse_FAILURE_2}, "failed"},
	} {
		t.Run(name, func(t *testing.T) {
			r, _ := relayWith(&test.fake)
			wantCode(t, r.Send(people("600100200"), NewMessage("hi")), test.code)
		})
	}
	r, _ := relayWith(&fake{session: "s"})
	wantCode(t, r.Send(people(), NewMessage("hi")), "failed")
	wantCode(t, r.Send(people("600100200"), NewMessage("")), "failed")
}

func TestReadAndDelete(t *testing.T) {
	text := func(id, body string, at int64) *gmproto.Message {
		return &gmproto.Message{MessageID: id, Timestamp: at, MessageInfo: []*gmproto.MessageInfo{{
			Data: &gmproto.MessageInfo_MessageContent{MessageContent: &gmproto.MessageContent{Content: body}},
		}}}
	}
	f := &fake{session: "s", conversations: []*gmproto.Conversation{chat("a", 1, "+48600100200")}, messages: []*gmproto.Message{
		text("m1", "ok", 5_000_900_000), text("m2", "no", 5_000_100_000), text("m3", "ok", 5_000_100_000), text("m4", "ok", 9_000_000_000),
	}}
	r, _ := relayWith(f)
	who := people("600100200")
	for _, err := range []error{r.MarkRead(who), r.MarkRead(people("1")), r.DeleteMessage(who, 5_000_000, "ok"), r.DeleteConversation(who)} {
		if err != nil {
			t.Fatal(err)
		}
	}
	if want := []string{"connect", "read a last-a", "delete m3", "drop a 600100200"}; !slices.Equal(f.calls, want) {
		t.Fatalf("calls %q, want %q", f.calls, want)
	}
	wantCode(t, r.DeleteMessage(who, 7_000_000, "ok"), "not_found")
	wantCode(t, r.DeleteConversation(people("1")), "not_found")
}

func TestPairing(t *testing.T) {
	f := &fake{out: true}
	r, h := relayWith(f)
	first, _ := r.Pair()
	next, _ := r.Pair()
	if first != "first" || next != "next" {
		t.Fatalf("codes %q, %q", first, next)
	}
	r.onEvent(&events.AuthTokenRefreshed{})
	if h.sessions != nil {
		t.Fatal("stored a link that does not exist yet")
	}
	f.out = false
	r.onEvent(&events.PairSuccessful{})
	if err := r.Connect(); err != nil || slices.Contains(f.calls, "connect") {
		t.Fatalf("connected twice: %v %q", err, f.calls)
	}
	// Another login would throw away the keys of this one.
	_, err := r.Pair()
	wantCode(t, err, "failed")
	r.onEvent(&events.PhoneNotResponding{})
	r.onEvent(&events.PhoneRespondingAgain{})
	r.onEvent(&events.ListenFatalError{Error: errors.New("odd")})
	r.onEvent(&events.ListenFatalError{Error: libgm.ErrPairingKeysRejected})
	if want := []string{StatePaired, StateSilent, StateBack, StateSilent, StateUnpaired}; !slices.Equal(h.states, want) {
		t.Fatalf("states %q, want %q", h.states, want)
	}
	if len(h.sessions) != 2 || h.sessions[1] != "" {
		t.Fatalf("sessions %q", h.sessions)
	}
	if again, err := Open(h.sessions[0], h); err != nil || again.auth.RequestCrypto == nil {
		t.Fatalf("a stored link does not open: %v", err)
	}
	_, err = Open("{", h)
	wantCode(t, err, "unpaired")
}

func TestLeavingTheCodeStartsOver(t *testing.T) {
	f := &fake{out: true}
	r, _ := relayWith(f)
	for _, want := range []string{"first", "next"} {
		if code, err := r.Pair(); err != nil || code != want {
			t.Fatalf("code %q, error %v, want %q", code, err, want)
		}
	}
	r.Disconnect()
	if code, _ := r.Pair(); code != "first" {
		t.Fatalf("nobody listens for the scan of %q", code)
	}
}

func TestNumbers(t *testing.T) {
	for number, want := range map[string]string{
		"+48 600-100-200": "600100200", "600100200": "600100200", "7455": "7455", "InPost": "inpost", "Bank24": "bank24",
	} {
		if got := key(number); got != want {
			t.Errorf("key(%q) = %q, want %q", number, got, want)
		}
	}
}

func TestOfflineIsSaidWithoutDetails(t *testing.T) {
	down := &url.Error{Op: "Post", URL: "https://example.org/x", Err: &net.DNSError{Err: "no such host"}}
	want := "offline: Google Messages cannot be reached. Check the internet connection."
	if got := notSent(down).Error(); got != want {
		t.Errorf("got %q, want %q", got, want)
	}
	// Anything else might not be the connection.
	if got := notSent(errors.New("odd answer")).Error(); !strings.Contains(got, "odd answer") {
		t.Errorf("%q hides the cause", got)
	}
}
