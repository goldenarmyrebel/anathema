import unittest

from xhci_report_inventory import inventory


class InventoryTest(unittest.TestCase):
    def test_reporter_metadata_is_not_a_live_counter(self):
        self.assertEqual(list(inventory([{
            "IORegistryEntryName": "XHC0",
            "IOObjectClass": "IOPCIDevice",
            "class-code": bytes.fromhex("30030c00"),
            "IORegistryEntryID": 7,
            "IOReportLegend": [{"IOReportGroupName": "Interrupt Statistics",
                                "IOReportChannels": [[2, 0, "First level count"]]}],
        }])), [{"service": "XHC0", "class": "IOPCIDevice", "registry_id": 7,
                "reporter": "advertised", "channels": [{"id": 2, "name": "First level count"}]}])

    def test_missing_is_not_zero_and_unrelated_reporters_are_ignored(self):
        result = list(inventory([{"IORegistryEntryName": "root", "IORegistryEntryChildren": [
            {"IORegistryEntryName": "other", "IOObjectClass": "Other"},
            {"IOObjectClass": "AppleUSBXHCIPCI", "IOReportLegend": [{}]},
        ]}]))
        self.assertEqual(len(result), 1)
        self.assertEqual(result[0]["reporter"], "not_advertised")
        self.assertNotIn("count", result[0])


if __name__ == "__main__":
    unittest.main()
