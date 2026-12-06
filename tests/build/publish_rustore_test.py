"""RuStore API tests with fake transport: no uploads, moderation or publication."""

from __future__ import annotations

import base64
import io
import json
import os
import ssl
import sys
import tempfile
import unittest
from pathlib import Path
from datetime import datetime, timedelta, timezone
from unittest.mock import Mock, patch
from urllib.error import HTTPError, URLError

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT))
import publish_rustore as publisher


class RuStoreTest(unittest.TestCase):
    def setUp(self) -> None:
        directory: Path = ROOT / "temp/ui-review/rustore-tests"
        directory.mkdir(parents=True, exist_ok=True)
        self.temporary = tempfile.TemporaryDirectory(dir=directory)
        self.apk: Path = Path(self.temporary.name) / "Panda-1.0.1.apk"
        self.apk.write_bytes(b"fixture APK bytes")
        self.path: str = "/public/v1/application/org.example.panda/version"
        self.active: dict = {"versionId": 10, "versionCode": 1, "versionStatus": "ACTIVE", "publishType": "MANUAL"}
        self.draft: dict = {"versionId": 11, "versionCode": 2, "versionStatus": "DRAFT", "publishType": "MANUAL"}
        self.enterContext(patch.object(publisher, "android_app_name", return_value="Учимся с лисой"))

    def tearDown(self) -> None:
        self.temporary.cleanup()

    def test_no_action_or_implicit_version_is_accepted(self) -> None:
        for arguments in ([], ["submit"], ["publish"], ["publish", "--version-id", "0"]):
            with self.subTest(arguments=arguments), patch("sys.stderr", new_callable=io.StringIO), self.assertRaises(SystemExit):
                publisher.parse_arguments(arguments)

    def test_auth_signature_matches_the_official_sha512_rsa_contract(self) -> None:
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import padding, rsa
        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        encoded: str = base64.b64encode(key.private_bytes(serialization.Encoding.DER,
                         serialization.PrivateFormat.PKCS8, serialization.NoEncryption())).decode()
        payload: dict = publisher.authentication_payload("123", encoded)
        key.public_key().verify(base64.b64decode(payload["signature"]),
                                ("123" + payload["timestamp"]).encode(), padding.PKCS1v15(), hashes.SHA512())
        self.assertEqual(payload["keyId"], "123")
        self.assertNotIn(encoded, json.dumps(payload))
        with self.assertRaisesRegex(RuntimeError, "Base64 RSA private key"):
            publisher.authentication_payload("123", "not-a-private-key")

    def test_missing_api_credentials_make_no_requests(self) -> None:
        with patch.dict(os.environ, {}, clear=True):
            client = publisher.RuStoreClient()
            with patch.object(client, "request") as request, self.assertRaisesRegex(RuntimeError, "RUSTORE_API_KEY_ID"):
                client.authenticate()
            request.assert_not_called()

    def test_ca_environment_adds_trust_without_disabling_https_verification(self) -> None:
        from cryptography import x509
        from cryptography.hazmat.primitives import hashes, serialization
        from cryptography.hazmat.primitives.asymmetric import rsa
        from cryptography.x509.oid import NameOID
        key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
        name = x509.Name([x509.NameAttribute(NameOID.COMMON_NAME, "Isolated RuStore CA fixture")])
        now: datetime = datetime.now(timezone.utc)
        certificate = (x509.CertificateBuilder().subject_name(name).issuer_name(name)
                       .public_key(key.public_key()).serial_number(x509.random_serial_number())
                       .not_valid_before(now - timedelta(days=1)).not_valid_after(now + timedelta(days=1))
                       .add_extension(x509.BasicConstraints(ca=True, path_length=None), critical=True)
                       .sign(key, hashes.SHA256()))
        encoded: str = base64.b64encode(certificate.public_bytes(serialization.Encoding.PEM)).decode()
        with patch.dict(os.environ, {"RUSTORE_CA_CERT": encoded}):
            context: ssl.SSLContext = publisher.rustore_tls_context()
            self.assertTrue(context.check_hostname)
            self.assertEqual(context.verify_mode, ssl.CERT_REQUIRED)
            self.assertIn(certificate.public_bytes(serialization.Encoding.DER), context.get_ca_certs(binary_form=True))
            with patch.object(publisher, "build_opener") as build:
                publisher.RuStoreClient()
            self.assertIsInstance(build.call_args.args[0], publisher.NoRedirects)
            self.assertIsInstance(build.call_args.args[1], publisher.HTTPSHandler)
            self.assertEqual(build.call_args.args[1]._context.verify_mode, ssl.CERT_REQUIRED)
        with patch.dict(os.environ, {}, clear=True):
            default: ssl.SSLContext = publisher.rustore_tls_context()
        self.assertNotIn(certificate.public_bytes(serialization.Encoding.DER), default.get_ca_certs(binary_form=True))
        self.assertTrue(default.check_hostname)
        self.assertEqual(default.verify_mode, ssl.CERT_REQUIRED)

    def test_invalid_ca_environment_is_rejected_without_printing_its_value(self) -> None:
        for value in ("invalid-private-value", base64.b64encode(b"not a certificate").decode(),
                      base64.b64encode(b"\xff").decode()):
            with self.subTest(value=value), patch.dict(os.environ, {"RUSTORE_CA_CERT": value}), \
                    self.assertRaisesRegex(RuntimeError, "RUSTORE_CA_CERT") as error:
                publisher.RuStoreClient()
            self.assertNotIn(value, str(error.exception))

    def test_missing_tls_trust_reports_the_ca_environment_and_does_not_retry(self) -> None:
        client = publisher.RuStoreClient()
        failure: URLError = URLError(ssl.SSLCertVerificationError(1, "fixture untrusted issuer"))
        with patch.object(client.opener, "open", side_effect=failure) as opened:
            with self.assertRaisesRegex(RuntimeError, "RUSTORE_CA_CERT"):
                client.request("GET", self.path)
        opened.assert_called_once()

    def test_draft_upload_is_manual_and_does_not_submit_or_publish(self) -> None:
        args = publisher.parse_arguments(["upload", str(self.apk), "--moderator-comment", "Обучающая игра"])
        client = Mock()
        client.request.side_effect = [11, None]
        with patch("sys.stdout", new_callable=io.StringIO) as output:
            publisher.upload_release(client, self.path, args, [self.active], 2)
        self.assertEqual(client.request.call_args_list[0].args,
                         ("POST", self.path, {"appName": "Учимся с лисой", "publishType": "MANUAL", "partialValue": 100, "moderInfo": "Обучающая игра"}))
        self.assertEqual(client.request.call_args_list[1].args,
                         ("POST", self.path + "/11/apk?isMainApk=true&servicesType=Unknown"))
        self.assertEqual(client.request.call_count, 2)
        self.assertIn("Not submitted or published", output.getvalue())

    def test_no_active_version_existing_draft_or_stale_code_prevents_creation(self) -> None:
        args = publisher.parse_arguments(["upload", str(self.apk)])
        for entries, code, message in (([], 2, "active app version"),
                                        ([self.active, self.draft], 3, "existing draft"),
                                        ([self.active], 1, "versionCode")):
            with self.subTest(message=message):
                client = Mock()
                with self.assertRaisesRegex(RuntimeError, message):
                    publisher.upload_release(client, self.path, args, entries, code)
                client.request.assert_not_called()

    def test_resume_reuses_the_explicit_draft_without_replacing_it(self) -> None:
        args = publisher.parse_arguments(["upload", str(self.apk), "--version-id", "11"])
        client = Mock()
        with patch("sys.stdout", new_callable=io.StringIO):
            publisher.upload_release(client, self.path, args, [self.active, self.draft], 2)
        client.request.assert_called_once_with("POST", self.path + "/11/apk?isMainApk=true&servicesType=Unknown", apk=self.apk)

    def test_upload_failure_reports_the_created_id_without_retry_or_delete(self) -> None:
        client = Mock()
        client.request.side_effect = [11, RuntimeError("upload failed")]
        with patch("sys.stdout", new_callable=io.StringIO) as output, self.assertRaisesRegex(RuntimeError, "upload failed"):
            publisher.upload_release(client, self.path, publisher.parse_arguments(["upload", str(self.apk)]), [self.active], 2)
        self.assertIn("--version-id 11", output.getvalue())
        self.assertEqual(client.request.call_count, 2)

    def test_status_submit_and_publish_use_separate_api_actions(self) -> None:
        cases: list[tuple[str, str, str | None]] = [("status", "DRAFT", None), ("submit", "DRAFT", "commit"),
                                                   ("publish", "READY_FOR_PUBLICATION", "publish")]
        for action, status, endpoint in cases:
            with self.subTest(action=action), patch.object(publisher, "RuStoreClient") as factory, \
                    patch.object(publisher, "android_identity", return_value=("org.example.panda", 2, "1.0.1")), \
                    patch("sys.stdout", new_callable=io.StringIO):
                client = factory.return_value
                client.versions.return_value = [dict(self.draft, versionStatus=status)]
                self.assertEqual(publisher.main([action, "--version-id", "11"]), 0)
                if endpoint:
                    client.request.assert_called_once_with("POST", self.path + "/11/" + endpoint)
                else:
                    client.request.assert_not_called()
        for status, mode in (("DRAFT", "MANUAL"), ("READY_FOR_PUBLICATION", "INSTANTLY")):
            with self.assertRaisesRegex(RuntimeError, "READY_FOR_PUBLICATION"):
                publisher.require_version([dict(self.draft, versionStatus=status, publishType=mode)], 11, "READY_FOR_PUBLICATION")

    def test_upload_validates_apk_before_authentication(self) -> None:
        with patch.object(publisher, "verify_apk", side_effect=RuntimeError("debuggable")), \
                patch.object(publisher, "android_build_tools"), patch.object(publisher, "RuStoreClient") as client:
            with self.assertRaisesRegex(RuntimeError, "debuggable"):
                publisher.main(["upload", str(self.apk)])
            client.assert_not_called()

    def test_versions_follow_pagination(self) -> None:
        client = publisher.RuStoreClient()
        with patch.object(client, "request", side_effect=[{"content": [self.active], "totalPages": 2},
                                                          {"content": [self.draft], "totalPages": 2}]) as request:
            self.assertEqual(client.versions(self.path), [self.active, self.draft])
        self.assertEqual(request.call_args_list[1].args, ("GET", self.path + "?page=1&size=100"))

    def test_transport_streams_multipart_and_never_prints_tokens(self) -> None:
        client = publisher.RuStoreClient()
        client.token = "fixture-token"
        response = Mock()
        response.__enter__ = Mock(return_value=io.StringIO('{"code":"OK","body":null}'))
        response.__exit__ = Mock(return_value=False)
        with patch.object(client.opener, "open", return_value=response) as opened:
            client.request("POST", self.path + "/11/apk", apk=self.apk)
        request = opened.call_args.args[0]
        data: bytes = b"".join(request.data)
        self.assertEqual(int(request.get_header("Content-length")), len(data))
        self.assertIn(b'name="file"', data)
        self.assertIn(self.apk.read_bytes(), data)
        self.assertNotIn(b"fixture-token", data)
        error = HTTPError(publisher.API, 400, "failure", {}, io.BytesIO(b'{"message":"fixture-token denied"}'))
        with patch.object(client.opener, "open", side_effect=error) as opened:
            with self.assertRaisesRegex(RuntimeError, r"\[hidden\] denied") as result:
                client.request("POST", self.path)
        self.assertNotIn("fixture-token", str(result.exception))
        self.assertEqual(opened.call_count, 1)
        self.assertIsNone(publisher.NoRedirects().redirect_request(request, None, 302, "redirect", {}, "https://example.org"))


if __name__ == "__main__":
    unittest.main()
