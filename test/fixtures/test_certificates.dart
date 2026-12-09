/// Real X.509 certificates used as parser fixtures.
///
/// Both are self-signed with the same subject, so they share an issuer, and
/// were generated with explicit serial numbers so identity comparison has a
/// known expected value:
///
/// ```
/// openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
///   -keyout k1.pem -out c1.pem \
///   -subj "/CN=x509 cert store test CA/O=x509 cert store" \
///   -set_serial 0x1234567890
/// ```
///
/// Same issuer, different serial, means the pair must compare as *different*
/// identities - the case that distinguishes real identity comparison from a
/// parser that only reads the issuer.
library;

/// Serial `0x1234567890`, notBefore `2026-09-03T06:20:53Z`.
const String certificateOneBase64 =
    'MIIDSjCCAjKgAwIBAgIFEjRWeJAwDQYJKoZIhvcNAQELBQAwPDEgMB4GA1UEAwwXeDUwOSBjZXJ0IHN0b3JlIHRlc3QgQ0ExGDAWBgNVBAoMD3g1MDkgY2VydCBzdG9yZTAeFw0yNjA5MDMwNjIwNTNaFw0zNjA4MzEwNjIwNTNaMDwxIDAeBgNVBAMMF3g1MDkgY2VydCBzdG9yZSB0ZXN0IENBMRgwFgYDVQQKDA94NTA5IGNlcnQgc3RvcmUwggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCvrgdNB88YXh7hMH2h2373RqsAg3LjmF4aGp67mmcn9nanof8nrbNQfPZa0fVi/dv8CnStM45YUR7WJ0CjQeRo/TugpsZljxvwwoOyWFluxOUeh2OdDvtSftTNozbtYWV42cBHCCE3M2SHdInCaLoVVSdzuAMv/xmzzkqQy8uxnvtJjRaBwB94WsYME0kptz/Z+QTRjvjU+5F7BaasHTHALMvaXdLdxRpocqec2jr4CG2rOGjUDyE2YYGfhMdOadvbNo0hmmYKvUSeFRmImbhlozYJ8rAFqe5oNpTNqfDMYnzHKMi454pZiIQ3GxwEVv6qnN8jugqZdRBhTQDl6NUxAgMBAAGjUzBRMB0GA1UdDgQWBBQijwRFxt8FQfZHdD6Y3I0CpuEYOTAfBgNVHSMEGDAWgBQijwRFxt8FQfZHdD6Y3I0CpuEYOTAPBgNVHRMBAf8EBTADAQH/MA0GCSqGSIb3DQEBCwUAA4IBAQA9NgjA2zVkNPwCmZ6hZ0JSoSJ5ayx9jVUkic+hh+0bhhI1AuJ3VO7+ACH2HmL5se/HAfAKS1GClX03qqkcVL0sTr83SNj/ZAU27Sv4g4jlhA6d8d9H24pAcZuX9boKRPELUgIE1DwuVDKOumqjbD7lHMqUw6MOyFcoqo78gm0+6RGKZPDmSGsVzNNBHOK+s5kxHzFKvJNez3+Clco2J+aAfsKkpXN+Qb7CQmCJihUHKypdsDhyf3KpSuEXsqKGelRhrRNkirksrt61KpBrkhvQrNbjOSB1yLfxnw0lPagJEymU5VrCHuT1XRgs8oLOmGl8niFHzN5UFbTHOWXD+gu/';

/// Serial `0x0FEDCBA987`, same issuer and notBefore as [certificateOneBase64].
const String certificateTwoBase64 =
    'MIIDSjCCAjKgAwIBAgIFD+3LqYcwDQYJKoZIhvcNAQELBQAwPDEgMB4GA1UEAwwXeDUwOSBjZXJ0IHN0b3JlIHRlc3QgQ0ExGDAWBgNVBAoMD3g1MDkgY2VydCBzdG9yZTAeFw0yNjA5MDMwNjIwNTNaFw0zNjA4MzEwNjIwNTNaMDwxIDAeBgNVBAMMF3g1MDkgY2VydCBzdG9yZSB0ZXN0IENBMRgwFgYDVQQKDA94NTA5IGNlcnQgc3RvcmUwggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCpNgbdt0BGjVUEQ17wL5SK8HTenoBa8VyqQ1aFo7XzrseDh/15YeVp7hGJ0pCcbyaUxMsqy5mK3Biy3T27xqkCbQLAiQPETxiPIXTuPv3PtnziEEGfMD4UXnZ4wjwlzYCZkyw51hWWspm4jL4sFv2oTGo3BZAgq+ZjcMTR9cLKt5zQ58uiAXoI1Uot3T8JdT/bfERCoZKE8xozjm2Rw1hmiGNfXTmBrKlUyOLHc3ig6eqtB7qMWJEz4oZFecU2piq4GPH1d8RZjSg/6eDidKXp4N4EVBa8ZZs2d7St8Nw22F2wSMR832LFYZQKC9ljWzXZV/LFf2OGXBDwkQwm1BbdAgMBAAGjUzBRMB0GA1UdDgQWBBRLup54uc0dB3BQkWm7dHqDexze/jAfBgNVHSMEGDAWgBRLup54uc0dB3BQkWm7dHqDexze/jAPBgNVHRMBAf8EBTADAQH/MA0GCSqGSIb3DQEBCwUAA4IBAQA37mrbEMQ8/nLYqpoa8L/pxbAhnjaYmOijZ6ECdPf6xN8sSdw4n+s8fYb4Y782ksSbbcN/5Fa90+mo0nGOShiMp7osytdiBolukKYmvVe+EbQBF5p7hvpm5E+icJPZsk2zl2GZaAT/17bfdycr6Q5C3gQkbFuh4fmXXXpkJiKy77cydi0hs0sz4MUho3Alezrh7ggI+OFbLEiU+xcoVmzM38oj0MOgXqlNNN0rTdLdW+jg7r0n0JXkUHqBKog3LfzA+mWn+X6BAE/+C4pR8mMVqrR1lDNxAAJk9GcI4aqZ2BrWsd6+6TXrux2xsfh1mD1XMBZefvwyIU7umZyj/fip';

/// Same issuer, subject and serial as [certificateOneBase64], with a key of
/// its own: the same (issuer, serial) identity, different DER.
///
/// ```
/// openssl req -x509 -newkey rsa:2048 -sha256 -days 3650 -nodes \
///   -keyout twin.key -out twin.pem \
///   -subj "/CN=x509 cert store test CA/O=x509 cert store" \
///   -set_serial 0x1234567890
/// ```
///
/// Serial `0x1234567890`, notBefore `2026-12-09T00:06:57Z`.
const String certificateOneTwinBase64 =
    'MIIDSjCCAjKgAwIBAgIFEjRWeJAwDQYJKoZIhvcNAQELBQAwPDEgMB4GA1UEAwwXeDUwOSBjZXJ0IHN0b3JlIHRlc3QgQ0ExGDAWBgNVBAoMD3g1MDkgY2VydCBzdG9yZTAeFw0yNjEyMDkwMDA2NTdaFw0zNjEyMDYwMDA2NTdaMDwxIDAeBgNVBAMMF3g1MDkgY2VydCBzdG9yZSB0ZXN0IENBMRgwFgYDVQQKDA94NTA5IGNlcnQgc3RvcmUwggEiMA0GCSqGSIb3DQEBAQUAA4IBDwAwggEKAoIBAQCvLVoB2c84LUzCFwmcGZ1QomXa4r/s39ZsXSXBmUL2e9w3K7ZOKJ+SAiI+hxJ+pSO8Fk3bZhFReQRQ5C5KwvU/8VtCXFg5qt80+2PuZSETc4FCTznZi4GLP3O5jRGi8j8qazLTdLvu4X0+yiYdycy1/yNWv1UARMIoNykFbiIJW6LKAEiXmfaaIAOgFB0AJuzBEvh+6/L9dSzNhlC0/pm0N9NCpjrAycDp6AmpdiXsd2j4QDQWcKAEisHe7/d0stvmX2z91BdgtyvBKHPO18H9Y2c+aVrjz9jWmF/YG5W7y4yPcALyAfPgyfDiBqP4BVU10EkvCYIgtgL5B3qILdJrAgMBAAGjUzBRMB0GA1UdDgQWBBRgON2wJpI0c03Z4t+8EgmmyiCRVDAfBgNVHSMEGDAWgBRgON2wJpI0c03Z4t+8EgmmyiCRVDAPBgNVHRMBAf8EBTADAQH/MA0GCSqGSIb3DQEBCwUAA4IBAQBx/wqTqD/mx9QgoIrLFlqaroZP/+2sTn1OmMmsC6KxcVhx0fahEDo5uCcYaZMZ0qUrC9BQArGJMwwKhoFQq7ZelogIcdersIala0P0gndQzFIQCQGAaEMPxCq/geeb4Cfyta5QrHihmnOSlTJRvhY/cY1+9naMtCUZXGqbjKqV1BWa5NhgXa5xxH7oVqxwMIB8PwI9dOXw6ssVEI+kHa2EGri/2C0BDHr66u9pKbHpAynMImNinK8ErcFc9gK9jcjv2B7aQSewUvDFWTGFK4ozwmnsuypixiG8uolXHHawIkGx1M0gd0k6tV3uah2yzzQfH7Lwg1mXCUwlrLdBt70+';

/// SHA-1 thumbprint of [certificateOneBase64], as `certutil` and
/// `security` take it.
const String certificateOneThumbprint =
    'A11CD2FC8D1C034B4F2C2A41D1AB428DD115CC76';

/// `certificateOneBase64` serial number, as the DER INTEGER content octets.
const List<int> certificateOneSerial = [0x12, 0x34, 0x56, 0x78, 0x90];

/// `certificateTwoBase64` serial number.
const List<int> certificateTwoSerial = [0x0F, 0xED, 0xCB, 0xA9, 0x87];

/// The `notBefore` both fixtures carry.
final DateTime certificateNotBefore = DateTime.utc(2026, 9, 3, 6, 20, 53);

/// A v1 certificate: its `TBSCertificate` carries no `[0] version` field.
///
/// OpenSSL 3 always writes v3, so this one comes from LibreSSL, which writes
/// v1 when no extensions are requested:
///
/// ```
/// /usr/bin/openssl x509 -req -in r.csr -signkey k.pem -days 3650 \
///   -set_serial 0x0A0B0C -sha256 -out v1.pem
/// ```
///
/// Serial `0x0A0B0C`, subject `/CN=x509 cert store v1 test/O=x509 cert store`.
const String certificateV1Base64 =
    'MIIC7jCCAdYCAwoLDDANBgkqhkiG9w0BAQsFADA8MSAwHgYDVQQDDBd4NTA5IGNlcnQgc3RvcmUgdjEgdGVzdDEYMBYGA1UECgwPeDUwOSBjZXJ0IHN0b3JlMB4XDTI2MTAyNDA0MjczOFoXDTM2MTAyMTA0MjczOFowPDEgMB4GA1UEAwwXeDUwOSBjZXJ0IHN0b3JlIHYxIHRlc3QxGDAWBgNVBAoMD3g1MDkgY2VydCBzdG9yZTCCASIwDQYJKoZIhvcNAQEBBQADggEPADCCAQoCggEBAJ8fnm0RzwQVev/B/AkhX+QXk3mniKWZK1LkH6Qap25biFmtCObbD9/kyxgqL66EYncDEx6I1g5GHK58R5SnzdQXVyQZOeJ+bq66Hp1/EqcVb6AdEskuRcYm+cxKkD1HxEMfx8R1Dp9kbYWIOdJo3E/RO8PixwPTO1eCxy/uMtZrib/iMyRiMdcXqptiDIYL6/TTfO3oNN8AQHlUM2/9hiK7QQudBd6TCT3TTwjneqdSh+Y6vWhsQaOGHi2Xu02NIfR581d+J0m5AwDxOCTwySjVIZ8EYq+rmIAVHHqAtnGIIH+2PX6/91rrVqrQ6KAa3io9Rap2zypOfuKvwJSkzJkCAwEAATANBgkqhkiG9w0BAQsFAAOCAQEAIZFL2ka1Ex3wztcHj0CrqN+jSU7SZIsE4ec7zOrIQRvIBHxOixPN3YpwNIiP3O3onebptSOUpEQAakZp0J9R7djX9B6YPMZ9cpnWGB0xX4xDaP82N9q7NsosZZVuDjoychmTDLQH0TAgP+bfNW3WuFm1sEz+/v0wcEDjR/LTnClhsj2fe4NH7fzlVZO/7wJ7qvYQtxb9cNM/54HqvGoF6Of/deoozmFEvqc+IuQSQqVJfrHs1QNLBNd98bLoJgYqjjLJc4L9ktTAsOGRVHsRM6aduFTj9ZsyQ/2nVK8P5x3USbjVKbo2JNnThNzR2Vo0eDZnzP/lqqyFDljxRTOBnQ==';
