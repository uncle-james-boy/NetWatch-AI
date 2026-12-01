package main

import (
	"context"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"sync"
	"time"

	"github.com/aws/aws-lambda-go/lambda"
)

// ProbeRequest is the JSON shape accepted by the Lambda runtime.
type ProbeRequest struct {
	Targets         []string `json:"targets"`
	Body            string   `json:"body"`
	IsBase64Encoded bool     `json:"isBase64Encoded"`
}

// HTTPResult is one reachability measurement.
type HTTPResult struct {
	Target     string  `json:"target"`
	StatusCode int     `json:"status_code,omitempty"`
	LatencyMs  float64 `json:"latency_ms"`
	Timestamp  string  `json:"timestamp"`
	Error      string  `json:"error,omitempty"`
}

type ProbeResponse struct {
	Results []HTTPResult `json:"results"`
}

func probeTarget(ctx context.Context, target string, wg *sync.WaitGroup, results chan<- HTTPResult) {
	defer wg.Done()

	started := time.Now()
	request, err := http.NewRequestWithContext(ctx, http.MethodGet, target, nil)
	result := HTTPResult{Target: target, Timestamp: time.Now().UTC().Format(time.RFC3339)}
	if err != nil {
		result.Error = err.Error()
		results <- result
		return
	}

	client := &http.Client{Timeout: 5 * time.Second}
	response, err := client.Do(request)
	result.LatencyMs = float64(time.Since(started).Milliseconds())
	if err != nil {
		result.Error = err.Error()
	} else {
		result.StatusCode = response.StatusCode
		response.Body.Close()
	}
	results <- result
}

func handleRequest(ctx context.Context, request ProbeRequest) (ProbeResponse, error) {
	targets := request.Targets
	if request.Body != "" {
		body := []byte(request.Body)
		if request.IsBase64Encoded {
			decoded, err := base64.StdEncoding.DecodeString(request.Body)
			if err != nil {
				return ProbeResponse{}, fmt.Errorf("decode API request body: %w", err)
			}
			body = decoded
		}

		var payload struct {
			Targets []string `json:"targets"`
		}
		if err := json.Unmarshal(body, &payload); err != nil {
			return ProbeResponse{}, fmt.Errorf("parse API request body: %w", err)
		}
		targets = payload.Targets
	}

	if len(targets) == 0 {
		return ProbeResponse{}, &httpError{"targets must contain at least one URL"}
	}
	if len(targets) > 10 {
		return ProbeResponse{}, &httpError{"at most 10 targets are allowed per request"}
	}

	results := make(chan HTTPResult, len(targets))
	var wg sync.WaitGroup
	for _, target := range targets {
		wg.Add(1)
		go probeTarget(ctx, target, &wg, results)
	}
	wg.Wait()
	close(results)

	response := ProbeResponse{Results: make([]HTTPResult, 0, len(targets))}
	for result := range results {
		response.Results = append(response.Results, result)
	}
	return response, nil
}

type httpError struct{ message string }

func (e *httpError) Error() string { return e.message }

func main() {
	lambda.Start(handleRequest)
}
