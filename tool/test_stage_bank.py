import unittest

from stage_bank import parse_block


class ParseBlockTest(unittest.TestCase):
    def test_wrapped_decimal_is_not_an_option_label(self):
        lines = [
            {"text": "114. Ո՞ր ուղղությամբ կարող եք շարունակել", "x0": 42.5},
            {"text": "3.5 տոննա զանգվածով մեքենայով։", "x0": 69.5},
            {"text": "1. Միայն ձախ", "x0": 69.5},
            {"text": "2. Աջ, ձախ կամ հակառակ", "x0": 69.5},
            {"text": "3. Ցանկացած", "x0": 69.5},
            {"text": "Պատ.` 3", "x0": 69.5},
        ]
        number, prompt, options, key, issues = parse_block(lines)
        self.assertEqual(number, 114)
        self.assertIn("3.5 տոննա", prompt)
        self.assertEqual(options, ["Միայն ձախ", "Աջ, ձախ կամ հակառակ", "Ցանկացած"])
        self.assertEqual(key, 2)
        self.assertEqual(issues, [])
