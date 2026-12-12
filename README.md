# Timer_IRQ

#!/usr/bin/env bash
# Fault-injection check: apply each deliberate RTL bug, run the testbench,
# and confirm it reports TEST FAILED. Run from the project root.
set -u
W=$(mktemp -d); trap 'rm -rf "$W"' EXIT
detected=0; total=0
run() {  # name, file, sed expression
  rm -rf "$W/rtl"; cp -r rtl "$W/rtl"; sed -i "$3" "$W/rtl/$2"
  if diff -q "rtl/$2" "$W/rtl/$2" >/dev/null; then echo "NOT APPLIED: $1"; return; fi
  total=$((total+1))
  if iverilog -g2012 -o "$W/s" "$W"/rtl/*.v tb/tb_top.v 2>/dev/null && vvp "$W/s" | grep -q "RESULT: TEST FAILED"; then
    detected=$((detected+1)); echo "DETECTED:    $1"
  else echo "MISSED:      $1"; fi
}
run "period off-by-one"            timer_channel.v 's/count <= 32.d1) begin/count == 32'"'"'d0) begin/'
run "priority reversed"            irq_ctrl.v      's/for (i = N-1; i >= 0; i = i - 1)/for (i = 0; i < N; i = i + 1)/'
run "write-1-to-clear removed"     irq_ctrl.v      's/(pending \& ~clr)/pending/'
run "enable mask ignored"          irq_ctrl.v      's/assign active    = pending \& enable;/assign active = pending;/'
run "prescaler off-by-one"         timer_channel.v 's/pcnt >= presc/pcnt > presc/'
run "EN write reloads while run"   timer_channel.v 's/if (wdata\[0\] \&\& !en) begin/if (wdata[0]) begin/'
run "one-shot does not self-clear" timer_channel.v 's/            en    <= 1.b0;/            en <= en;/'
run "pslverr removed"              timer_irq_top.v 's/assign pslverr = access \& ~addr_ok;/assign pslverr = 1'"'"'b0;/'
echo "Detected $detected of $total injected faults"
