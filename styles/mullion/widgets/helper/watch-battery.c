// SPDX-License-Identifier: GPL-2.0-only
// Copyright (C) 2026 olujicz
//
// Prints the battery of every Apple Watch paired with an iPhone, read through
// the iPhone's companion_proxy service (libimobiledevice), one tab-separated
// line per watch:
//   <watch udid> <name> <level 0-100> <charging 0|1>
// Usage: watch-battery [-n] <iphone udid>   (-n: reach the iPhone over Wi-Fi)
// The idevices provider builds this on first use; see provider.zsh.
// Output is line-buffered, so a watch already printed survives the provider
// stopping a slow read at its timeout.

#include <stdio.h>
#include <string.h>
#include <libimobiledevice/libimobiledevice.h>
#include <libimobiledevice/companion_proxy.h>

static idevice_t device;

// The iPhone closes the service after each reply: one connection per request.
// The reply is a dict holding the one key asked for; returns that value.
static plist_t value(const char *watch, const char *key) {
    companion_proxy_client_t client = NULL;
    plist_t reply = NULL, result = NULL;
    if (companion_proxy_client_start_service(device, &client, "mullion") != COMPANION_PROXY_E_SUCCESS) return NULL;
    if (companion_proxy_get_value_from_registry(client, watch, key, &reply) == COMPANION_PROXY_E_SUCCESS && reply) {
        plist_t item = plist_get_node_type(reply) == PLIST_DICT ? plist_dict_get_item(reply, key) : reply;
        if (item) result = plist_copy(item);
        plist_free(reply);
    }
    companion_proxy_client_free(client);
    return result;
}

static long long number(plist_t node) {
    if (!node) return -1;
    if (plist_get_node_type(node) == PLIST_INT) {
        uint64_t v = 0;
        plist_get_uint_val(node, &v);
        return (long long)v;
    }
    if (plist_get_node_type(node) == PLIST_REAL) {
        double v = 0;
        plist_get_real_val(node, &v);
        return (long long)(v + 0.5);
    }
    return -1;
}

int main(int argc, char **argv) {
    enum idevice_options lookup = IDEVICE_LOOKUP_USBMUX;
    int arg = 1;
    setvbuf(stdout, NULL, _IOLBF, 0);
    if (arg < argc && strcmp(argv[arg], "-n") == 0) {
        lookup = IDEVICE_LOOKUP_NETWORK;
        arg++;
    }
    if (arg >= argc) {
        fprintf(stderr, "usage: watch-battery [-n] <iphone udid>\n");
        return 64;
    }
    if (idevice_new_with_options(&device, argv[arg], lookup) != IDEVICE_E_SUCCESS) return 1;

    companion_proxy_client_t client = NULL;
    plist_t watches = NULL;
    if (companion_proxy_client_start_service(device, &client, "mullion") != COMPANION_PROXY_E_SUCCESS) {
        idevice_free(device);
        return 2;
    }
    companion_proxy_get_device_registry(client, &watches);
    companion_proxy_client_free(client);

    uint32_t count = watches && plist_get_node_type(watches) == PLIST_ARRAY ? plist_array_get_size(watches) : 0;
    for (uint32_t i = 0; i < count; i++) {
        char *watch = NULL;
        plist_get_string_val(plist_array_get_item(watches, i), &watch);
        if (!watch) continue;
        plist_t level = value(watch, "BatteryCurrentCapacity");
        long long percent = number(level);
        if (percent >= 0) {
            plist_t charging = value(watch, "BatteryIsCharging");
            plist_t name = value(watch, "DeviceName");
            uint8_t on = 0;
            char *text = NULL;
            if (charging && plist_get_node_type(charging) == PLIST_BOOLEAN) plist_get_bool_val(charging, &on);
            if (name && plist_get_node_type(name) == PLIST_STRING) plist_get_string_val(name, &text);
            // Names are the owner's; keep the line format intact.
            for (char *c = text; c && *c; c++) if (*c == '\t' || *c == '\n') *c = ' ';
            printf("%s\t%s\t%lld\t%d\n", watch, text ? text : "Apple Watch", percent, on ? 1 : 0);
            plist_mem_free(text);
            plist_free(charging);
            plist_free(name);
        }
        plist_free(level);
        plist_mem_free(watch);
    }
    plist_free(watches);
    idevice_free(device);
    return 0;
}
