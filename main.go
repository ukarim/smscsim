package main

import (
	"log"
	"os"
	"strconv"
	"sync"
	"time"
)

var wg sync.WaitGroup

func main() {
	smscPort := getPort("SMSC_PORT", 2775)
	webPort := getPort("WEB_PORT", 12775)
	failedSubmits := "true" == os.Getenv("FAILED_SUBMITS")

	wg.Add(2)

	// start smpp server
	smsc := NewSmsc(failedSubmits)
	if ms := os.Getenv("DLR_DELAY_MS"); ms != "" {
		n, err := strconv.Atoi(ms)
		if err != nil || n < 0 {
			log.Fatalf("invalid DLR_DELAY_MS [%s]", ms)
		}
		smsc.DLRDelay = time.Duration(n) * time.Millisecond
	}
	go smsc.Start(smscPort, &wg)

	// start web server
	webServer := NewWebServer(smsc)
	go webServer.Start(webPort, &wg)

	wg.Wait()
}

func getPort(envVar string, defVal int) int {
	port := defVal
	portStr := os.Getenv(envVar)
	if portStr != "" {
		p, err := strconv.Atoi(portStr)
		if err != nil || p < 1 {
			log.Fatalf("invalid port %s [%s]", envVar, portStr)
		} else {
			port = p
		}
	}
	return port
}
