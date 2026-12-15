# HTTPS backend address update

- Admin: `https://sleep.tongshugene.net:8443/`
- iOS and Android API prefix: `https://sleep.tongshugene.net:8443/api/v1`
- iOS only uses a locally configured WorkBuddy gateway code for a WorkBuddy host.
  The self-hosted API receives no gateway bootstrap, share-code query, or gateway
  fallback authentication header.

## Verification

TLS verification succeeds without bypasses. The new admin page, OpenAPI and
`/api/v1/health-check` return HTTP 200. The password-reset request/confirm schemas
match the client's phone-or-email contract. An invalid phone request returns 422
without sending a message. These checks do not prove real SMS/email delivery.

## Existing installations and accounts

An installed app continues using its bundled backend configuration until updated.
Changing the service address invalidates the client's saved service binding;
sign in to the new service after installation. Local records are not deleted.
Account-scoped histories remain in their original service scope; this change
does not merge accounts, transfer cloud data, or rewrite report ownership.

## Password recovery investigation

The new server uses the WorkBuddy cloud SMS proxy; a direct SMS provider is not
configured. An empty upstream POST is rejected as invalid input, so it does not
test message delivery. A GET returning 501 does not establish a broken SMS
channel, since verification uses POST.

No corresponding send-failure entries were found in the inspected new-server
logs. The phone's exact channel and backend still need a real request correlated
with server logs. No real SMS/email, password reset, server configuration change,
or service restart was performed during these checks.
