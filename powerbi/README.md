# EventIQ in Power BI

Power BI Desktop is free, but it runs only on Windows.

## Connect the data

1. In the app, open **Insights > Connect Power BI** and choose **Create report key**.
2. In Power BI Desktop choose **Get data > Web** and paste the Events link from the app.
3. Choose **Basic** (not Anonymous). User name: your EventIQ e-mail. Password: the report key.
   If Power BI asks for the level, choose the address of the server.
4. Choose **Load**, then do the same with the Registrations link.
5. Check the names of the tables: they must be `events` and `registrations`.
6. In **Model view**, drag `events[event_id]` to `registrations[event_id]` (one to many).

The free online server sleeps when nobody uses it. If the first try fails, open the app,
wait a minute and try again.

## Build the report

- **View > Themes > Browse for themes**: choose `EventIQ_theme.json`.
- Add the measures from `measures.dax`.
- Good first page: cards for Attendance rate, No-shows, Seats filled and Average rating;
  a column chart of Registered and Attended by `starts_at` month; a bar chart of Attendance rate
  by `category`; and slicers for `organization` and `category`.

**Home > Refresh** loads the newest data. All times are in UTC (Jordan is 3 hours later).

## The tables

| Table | One row is | Columns |
|---|---|---|
| events | one event | title, category, organization, venue, status, times, capacity, registered, attended, cancelled, no_seat, is_finished |
| registrations | one person at one event | person, status, registered_at, checked_in_at, attended, rating |

A `capacity` of 0 means an open area without seats, for example for a bazaar.

`person` is a code, not a name: the same person always has the same code, so you can count
returning visitors. Names, e-mail addresses and comments are never sent to Power BI.
Organizers get only the events of their own clubs. Administrators get all of them.

The key is only for these two tables. It ends after 120 days or when you change your password.
