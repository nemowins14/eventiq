# EventIQ

An app for planning, running and attending university events.

**Download: https://eventiq-psut.onrender.com** (iPhone, Android and Windows)

The steps below run EventIQ on your own computer, with demo accounts.

```
EventIQ/
├── backend/              FastAPI server (Python)
│   ├── main.py           API routes and business rules
│   ├── db.py             database tables and demo data
│   ├── schemas.py        checks the data in each request
│   ├── security.py       passwords, login tokens, ticket codes
│   ├── insights.py       statistics for the Insights page and Power BI
│   ├── demo_history.py   optional: invented past events for a demonstration
│   └── tests/test_api.py automated tests
├── powerbi/              guide, measures and colours for Power BI
└── mobile/               Flutter app (Dart)
    └── lib/
        ├── main.dart           starts the app, bottom menu
        ├── core/api.dart       talks to the server
        ├── core/styles.dart    colours and shared widgets
        ├── core/charts.dart    the charts
        ├── ui/auth.dart        login, sign-up, server address
        ├── ui/student.dart     discover, tickets, feedback, profile
        ├── ui/organizer.dart   events, free venues, check-in, feedback, tasks
        ├── ui/insights.dart    statistics and Power BI
        ├── ui/team.dart        who can manage a club or check tickets
        └── ui/admin.dart       approvals, accounts, venues, organizations
```

You need two terminals: one for the server and one for the app.

## 1. Start the server

Python 3.10 or later is required.

Mac or Linux:

```bash
cd backend
python3 -m venv venv
source venv/bin/activate
pip install -r requirements.txt
python -m uvicorn main:app --host 0.0.0.0 --port 8000
```

Windows:

```bat
cd backend
python -m venv venv
venv\Scripts\activate
pip install -r requirements.txt
python -m uvicorn main:app --host 0.0.0.0 --port 8000
```

Open http://127.0.0.1:8000/health. You should see `"status":"ok"`.
All routes can be tried at http://127.0.0.1:8000/docs.
Keep this terminal open. Press Ctrl+C to stop the server.

## 2. Start the app

Flutter 3.35 or later is required (https://docs.flutter.dev/get-started).

```bash
cd mobile
flutter pub get
flutter run -d chrome
```

Chrome is the easiest way to begin. For a phone, connect it by USB and use `flutter run`.

## 3. Log in

Tap a demo account on the login screen, then **Log in**.

| Role | E-mail | Password |
|---|---|---|
| Student | student@eventiq.test | Student123! |
| Main organizer | organizer@eventiq.test | Organize123! |
| Ticket checker | member@eventiq.test | Member123! |
| Admin | admin@eventiq.test | Admin123! |

These accounts exist only on your own computer, not in the online version.

To fill the app and the Insights page with example events, log in as administrator and choose
**Admin > Example events > Add example events**. The same button removes them again.

To make accounts for the organizations, choose **Admin > Team accounts**. Every organization gets a
main organizer, an organizer and two ticket checkers. Change the passwords before real use.

## Who can do what

| Access | Allowed |
|---|---|
| Student | Register, tickets, feedback |
| Ticket checker | Also scans tickets of one club |
| Organizer | Also creates, edits and ends events, reads feedback, and sees the insights of all events |
| Main organizer | Also adds people to the team and chooses their access |
| Administrator | Everything: approvals, venues, all accounts, new passwords and blocking |

## Server address

The app finds the server by itself in Chrome and on an Android emulator.
In other cases, tap **Set backend address** on the login screen:

| Device | Address |
|---|---|
| Chrome, iPhone simulator | http://127.0.0.1:8000 |
| Android emulator | http://10.0.2.2:8000 |
| Real phone, same Wi-Fi | http://(IP address of the computer):8000 |
| FlutLab | an HTTPS address from a tunnel, see below |

To find the IP address: `ipconfig getifaddr en0` on a Mac, `ipconfig` on Windows.

**FlutLab** runs only the app, not the server. Start the server on your computer, install
[cloudflared](https://developers.cloudflare.com/cloudflare-one/connections/connect-networks/downloads/),
run `cloudflared tunnel --url http://localhost:8000`, and enter the `https://...trycloudflare.com`
address in the app. Use demo data only, because this address is public.

## Demonstration in five minutes

1. **Organizer:** Organize > New event > choose a venue > Submit event for approval.
2. **Admin:** Admin > Approve.
3. **Student:** Discover > open the event > Register for event > My tickets > Show QR ticket.
   Copy the code under the QR image if you have only one device.
4. **Organizer:** Organize > open the event > Scan QR, or Enter token. Try the same ticket twice.
5. **Student:** My tickets > Give feedback. **Organizer:** open the event to see the figures.

## Online version

Every push to `main` runs `.github/workflows/publish.yml`. It tests the server, builds the
Android and Windows apps, and publishes the download page in `site/`.
It also puts the finished page on the `website` branch, which `eventiq-psut.onrender.com` shows.
Render does not notice new versions: open the server and the site in its dashboard and choose
Manual Deploy > Deploy latest commit.
The online server is described in `render.yaml`. It has no demo accounts. Its administrator is
`admin@eventiq.test`, and the password is in the Render dashboard (EVENTIQ_ADMIN_PASSWORD).
To change it, edit that value and choose Save, rebuild and deploy.

## Tests

```bash
cd backend
python -m pytest -v
```

The tests use a temporary database, so your data does not change.

## Common problems

| Problem | Solution |
|---|---|
| Cannot reach backend | Start the server. Check the address. The phone must use the same Wi-Fi. |
| Works in Chrome but not on a phone | Start the server with `--host 0.0.0.0` and allow it in the firewall. |
| Port 8000 is in use | Use `--port 8001` and change the address in the app. |
| A new event is not visible | An administrator must approve it first. |
| The camera does not open | Allow the camera in the phone settings, or use Enter token. |
| Start again with fresh demo data | Stop the server, delete `backend/eventiq.db`, and start it again. |
