import unittest

from user_service import format_greeting, get_user


class UserServiceTest(unittest.TestCase):
    def test_get_user_returns_record(self) -> None:
        self.assertEqual(get_user("u-1")["name"], "Ada")

    def test_format_greeting(self) -> None:
        self.assertEqual(format_greeting("u-2"), "Hello, Linus!")

    def test_missing_user_raises(self) -> None:
        with self.assertRaises(KeyError):
            get_user("missing")


if __name__ == "__main__":
    unittest.main()
