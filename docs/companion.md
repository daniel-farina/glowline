# iPhone companion: design note

Apple Health data cannot be read on a Mac, so an iPhone app sends it. This page is the original design note. The built version lives in `companion/`, and the README section "Health from your iPhone" describes how to use it. Field names in the shipped record differ slightly from the table below.

## Route: private iCloud database

1. The iPhone app asks for read access to step count, active energy, walking and running distance, and stand hours.
2. It registers HealthKit background delivery for those types. iOS wakes the app when new data arrives, about once an hour for these totals. Opening the app refreshes at once.
3. On each wake the app sums today's values and saves them to one record in the user's private CloudKit database.
4. The Mac app, signed in to the same Apple ID, holds a subscription on that record. A silent push arrives, the Mac reads the record, and shows the figures as pills in the side zones.

## The record

One record, overwritten on every update.

| Field | Type | Meaning |
|---|---|---|
| `day` | String | Local calendar day the totals belong to, `YYYY-MM-DD` |
| `steps` | Int | Steps today |
| `activeEnergy` | Double | Active energy today, kilocalories |
| `distance` | Double | Walking and running distance today, metres |
| `standHours` | Int | Hours with a stand credit today |
| `updated` | Date | When the phone wrote the record |

## On the Mac

- The figures appear as pills from a source named `health`, through the same store every other source uses.
- A record whose `day` is not today, or whose `updated` is older than a few hours, is shown dimmed or not at all.
- A rise in `steps` counts as having moved and clears the sitting reminder.

## Limits

- Background delivery is hourly at best, so the figures lag. The sitting reminder is driven by the Mac for that reason.
- Both apps must be signed by the same developer team and share one iCloud container. The container identifier is permanent once created.
- The data passes through the user's own iCloud account and nowhere else.
