import unittest

from virtio_display_report import report


def pci(vga):
    devices = [{"id": {"vendor": 0x1af4, "device": 0x1050},
                "class_info": {"class": 0x380 if vga else 0x300}}]
    if vga:
        devices.append({"id": {"vendor": 0x1234, "device": 0x1111}})
    return {"return": [{"devices": devices}]}


class TraceTest(unittest.TestCase):
    def test_no_trace(self):
        r = report(pci(False), "", "")
        self.assertFalse(r["trace_observed"])
        self.assertEqual(r["virgl_feature_samples"], [])

    def test_fallback_is_not_submission(self):
        r = report(pci(True), "AnathemaFB: started: 20 modes\nanathema-dp: init(fb <ptr>, index 0) -> 1",
                   "virtio_gpu_features virgl 0\nvirtio_gpu_cmd_set_scanout 0\n"
                   "virtio_gpu_virgl_process_cmd: ctrl 0x103, error 0x1203")
        self.assertEqual(r["virtio_classes"], ["0x380"])
        self.assertTrue(r["standard_vga"] and r["guest_display_pipe"])
        self.assertEqual(r["context_submissions"], 0)
        self.assertEqual(r["virgl_feature_samples"], [0])
        self.assertEqual(r["control_errors"], {"0x103, error 0x1203": 1})

    def test_commands_and_fences_are_separate(self):
        r = report(pci(False), "", "virtio_gpu_cmd_ctx_submit 7\nvirtio_gpu_cmd_ctx_submit 8\n"
                   "virtio_gpu_fence_resp 7")
        self.assertEqual(r["context_submissions"], 2)
        self.assertEqual(r["fence_responses"], 1)
        self.assertFalse(r["standard_vga"])


if __name__ == "__main__":
    unittest.main()
