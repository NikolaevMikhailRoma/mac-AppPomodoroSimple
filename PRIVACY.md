# Privacy

Pomodoro has no servers and collects nothing. Your timer, settings and statistics stay on your devices.

## Google Calendar (Mac, experimental)

When you connect a Google account in **Settings → Experimental**:

- Pomodoro asks Google for `calendar.events.owned`, to add events to the calendars you own, and for your email
  address, to show which account is connected.
- For each finished work interval it creates one event in your primary calendar: the title, start, end and colour
  you chose. It does not read, change or delete any other event.
- The sign-in (a refresh token) is kept in your Mac's login Keychain, and the address in the app's preferences.
  The app sends them to Google only, and to nobody else.
- **Disconnect** revokes the access at Google and deletes both. You can also remove Pomodoro at
  [myaccount.google.com/permissions](https://myaccount.google.com/permissions).

Pomodoro's use of information received from Google APIs adheres to the
[Google API Services User Data Policy](https://developers.google.com/terms/api-services-user-data-policy),
including the Limited Use requirements.

## Sync between devices

The Mac and your phones talk to each other directly over your Wi-Fi, encrypted with a key made at pairing. Nothing
goes through a server.
