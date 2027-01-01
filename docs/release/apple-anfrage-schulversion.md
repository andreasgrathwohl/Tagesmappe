# Anfrage an Apple: Schulversion

Abschicken muss sie der Betreiber selbst, angemeldet im Entwicklerkonto: <https://developer.apple.com/contact/> → Vertrieb →
Weitere Fragen zum Vertrieb → E-Mail. Unter „App-Rezension“ gibt es kein Unterthema für Fragen vor der Einreichung (geprüft 2027-01-01). Zweiter
Weg: Videotermin „Meet with App Review“, dienstags und donnerstags, 30 Minuten; auch dort gibt Apple keine Vorabgenehmigung. Die Antwort mit Datum unten eintragen; sie entscheidet über Abschnitt C des Entwurfs
(`docs/superpowers/specs/2027-01-01-schulmodus-design.md`).

Wortlaut der Richtlinien geprüft am 2027-01-01 (Stand bei Apple: October 16, 2026).

## Text zum Absenden

```
Subject: Guideline question before submission: school edition sold directly to schools (3.1.3(c), 4.3(a), 2.4.5(vi))

Hello App Review Team,

I would like to confirm our plan before we build and submit it.

First app: Frontstage, [Apple ID, bundle ID]. It is a lesson organizer for teachers on iPad and Mac. It is currently in TestFlight and not
yet released. It will be free, and a single non-consumable in-app purchase will unlock additional classroom features. Nothing in the plan
below changes this app or its in-app purchase.

Planned second app: "Frontstage Schule", a separate app only for schools that buy access for their teaching staff.
- We sell it only directly to schools. The school orders from us and pays by invoice. There is no sale to individuals.
- The school gives each teacher a personal access code. The teacher enters it once to sign in. The school can deactivate codes and
  decide which functions, such as class lists, its teachers may use.
- The app contains no purchase, no price and no reference to other ways to buy.
- Students do not use the app and have no accounts.
- It shares most of its code with the first app.
- For review we will provide a working code for a demo school.

Our questions:

1. Does this app qualify as an Enterprise Service under guideline 3.1.3(c), so that teachers may use access their school has already
   purchased? Is an access code issued by the school acceptable as the sign-in, given that 3.1.1 rules out license keys?
2. Is a separate app with its own bundle ID acceptable under 4.3(a), given that 3.1.3(c) requires an app that is only sold directly to
   organizations? If not, which structure do you recommend?
3. Should we offer it as an unlisted app, as a custom app through Apple School Manager, or on the public App Store? Many teachers use
   personal iPads that their school does not manage.
4. For the Mac version, does a one-time sign-in with a school access code conflict with 2.4.5(vi)? If it does, may we distribute only the Mac
   version outside the Mac App Store with Developer ID and notarization?

Thank you for your help.

[Name]
[Team ID]
```

## Deutsche Fassung zum Mitlesen

- **Erste App:** Frontstage ist in TestFlight, noch nicht veröffentlicht, und bleibt mit dem Einmalkauf wie geplant.
- **Geplant:** eine eigene App nur für Schulen. Verkauf nur direkt, per Rechnung, nie an Einzelne. Die Schule verteilt persönliche Codes, kann sie
  sperren und Funktionen freigeben. In der App gibt es keinen Kauf, keinen Preis und keinen Hinweis auf andere Kaufwege.
- **Frage 1:** Fällt das unter 3.1.3(c), und ist der Code als Anmeldung zulässig, obwohl 3.1.1 Lizenzschlüssel ausschließt?
- **Frage 2:** Ist eine zweite App mit eigener Kennung trotz 4.3(a) in Ordnung? Wenn nicht, was empfiehlt Apple?
- **Frage 3:** Nicht gelistet, Custom App über Apple School Manager oder öffentlich? Viele Lehrkräfte nutzen private iPads.
- **Frage 4:** Widerspricht der Code am Mac 2.4.5(vi)? Darf dann nur die Mac-Fassung außerhalb des Mac App Store angeboten werden?

Eine Antwort von Apple ist keine Zusage für die spätere Prüfung.

## Antwort

Abgeschickt am 2027-01-01 an den Apple Developer Support (auf Auftrag von Andreas), Fallnummer 103060250483. Noch keine Antwort.
