# Bookora: core booking flow

Build the first working Bookora release around a real appointment booking journey, not a static mockup.

## What you will get
- A distinctive, responsive Bookora public page with a prominent booking experience.
- A guided flow: choose a service, select a staff member, pick a date and available time, enter contact details, review, and confirm.
- A confirmation screen with a booking reference and clear appointment summary.
- Booking lookup, cancellation, and rescheduling using the reference and email address.
- Real persisted services, staff, working hours, and appointments using Lovable Cloud.
- Server-side availability checks and an atomic booking operation that prevents overlapping appointments.

## Technical approach
- Enable Lovable Cloud and migrate a booking-focused schema with seeded demo business, service, staff, and schedule data.
- Use narrowly scoped public read policies for booking-page data; keep customer and appointment details private.
- Use TanStack server functions for public catalog reads, availability, booking creation, lookup, cancellation, and rescheduling.
- Use a database function for conflict-safe appointment creation and updates.
- Keep all secrets server-side and never expose customer records through public list endpoints.
- Add focused rule tests for slot calculation and overlap prevention, then verify the complete flow in the browser on desktop and mobile.

## Deferred to later milestones
Authentication, owner dashboards, CRM, calendar management, notifications, payments, subscriptions, analytics, and platform administration remain on the roadmap.

## Domain request
When a domain name arrives, use the domain connection workflow and complete the available setup steps.
