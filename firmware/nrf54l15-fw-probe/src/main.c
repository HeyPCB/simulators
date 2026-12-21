/* SPDX-License-Identifier: MIT */
/* fw-probe for the nRF54L15 (Zephyr), the behaviour of fw-probe/src/main.cpp:
 *   - the UART prints "boot nrf54l15" once at 115200 baud;
 *   - the LED (led0) toggles every 250 ms of uptime, and each toggle prints
 *     "led=<0|1> btn=<0|1> t=<ms>";
 *   - the button (sw0: to ground, pulled up, debounced 20 ms) prints
 *     "pressed" / "released".
 * The loop sleeps 1 ms a pass: on the simulated board code runs in no
 * simulated time, and only a wait lets the clock move on.
 */
#include <zephyr/kernel.h>
#include <zephyr/drivers/gpio.h>
#include <zephyr/sys/printk.h>

static const struct gpio_dt_spec led = GPIO_DT_SPEC_GET(DT_ALIAS(led0), gpios);
static const struct gpio_dt_spec btn = GPIO_DT_SPEC_GET(DT_ALIAS(sw0), gpios);

int main(void)
{
	if (!gpio_is_ready_dt(&led) || !gpio_is_ready_dt(&btn) ||
	    gpio_pin_configure_dt(&led, GPIO_OUTPUT_INACTIVE) != 0 ||
	    gpio_pin_configure_dt(&btn, GPIO_INPUT) != 0) {
		printk("probe: gpio setup failed\n");
		return 0;
	}
	printk("boot nrf54l15\n");

	int64_t last = k_uptime_get();
	int64_t changed = last;
	int on = 0, raw = 0, stable = 0;

	for (;;) {
		int64_t now = k_uptime_get();
		int r = gpio_pin_get_dt(&btn) > 0; /* active low: 1 = pressed */

		if (r != raw) {
			raw = r;
			changed = now;
		}
		if (r != stable && now - changed >= 20) {
			stable = r;
			printk("%s\n", stable ? "pressed" : "released");
		}
		if (now - last >= 250) {
			last += 250;
			on ^= 1;
			gpio_pin_set_dt(&led, on);
			printk("led=%d btn=%d t=%u\n", on, stable, (unsigned int)now);
		}
		k_msleep(1);
	}
	return 0;
}
