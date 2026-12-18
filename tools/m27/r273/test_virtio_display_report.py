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

    def test_requested_but_missing_probe(self):
        r = report(pci(True), "Kernel boot args: '-v anvirtcheck=1'\n",
                   "virtio_gpu_cmd_ctx_submit 7")
        d = r["guest_virtio_diagnostic"]
        self.assertTrue(d["requested"])
        self.assertEqual(d["stage"], "requested_no_probe_observed")
        self.assertEqual(d["probe_count"], 0)
        self.assertEqual(d["results"], [])

    def test_only_exact_live_boot_arg_counts(self):
        for serial in ("command line: anvirtcheck=1", "Kernel boot args: 'anvirtcheck=10'",
                       "Kernel boot args: 'other=anvirtcheck=1'"):
            with self.subTest(serial=serial):
                d = report(pci(True), serial, "")["guest_virtio_diagnostic"]
                self.assertFalse(d["requested"])
                self.assertEqual(d["stage"], "not_observed")

    def test_probe_rejected_before_queue(self):
        d = report(pci(True), "zenvirt: probe pci=10501af4 sub=11001af4 class=03800001\n"
                   "zenvirt: exclusive open failed\n", "")["guest_virtio_diagnostic"]
        self.assertEqual(d["stage"], "entered_without_queue_result")
        self.assertEqual(d["probe_count"], 1)
        self.assertEqual(d["messages"][-1], "exclusive open failed")

    def test_readback_requires_nonzero_requests_and_confirmed_reset(self):
        for n, ok, reset in ((0, 1, 1), (13, 0, 1), (13, 1, 0), (13, 1, 1)):
            serial = f"zenvirt: requests={n} pixels-and-teardown={ok} reset={reset}\n"
            d = report(pci(True), serial, "")["guest_virtio_diagnostic"]
            expected = "readback_passed" if n and ok and reset else "queue_attempt_incomplete"
            self.assertEqual(d["stage"], expected)
            self.assertEqual(d["results"][0]["requests"], n)

    def test_commands_and_fences_are_separate(self):
        r = report(pci(False), "", "virtio_gpu_cmd_ctx_submit 7\nvirtio_gpu_cmd_ctx_submit 8\n"
                   "virtio_gpu_fence_resp 7")
        self.assertEqual(r["context_submissions"], 2)
        self.assertEqual(r["fence_responses"], 1)
        self.assertFalse(r["standard_vga"])


if __name__ == "__main__":
    unittest.main()
