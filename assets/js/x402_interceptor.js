(function () {
  // Prevent multiple injections
  if (window.x402InterceptorInjected) return;
  window.x402InterceptorInjected = true;

  console.log("NullPass: x402 Interceptor Initialized");

  const originalFetch = window.fetch;
  const originalXHR = window.XMLHttpRequest;

  // Intercept fetch
  window.fetch = async function (...args) {
    const response = await originalFetch.apply(this, args);

    if (response.status === 402) {
      console.log("NullPass: Intercepted 402 Payment Required");

      // Clone response to read body without consuming original stream
      const clonedResponse = response.clone();
      let paymentData;
      try {
        paymentData = await clonedResponse.json();
      } catch (e) {
        console.error("NullPass: Failed to parse 402 response body", e);
        return response;
      }

      return new Promise((resolve, reject) => {
        const requestId = Date.now().toString();

        // Send to Flutter
        window.NullWallet.postMessage(JSON.stringify({
          type: 'x402_payment',
          requestId: requestId,
          data: paymentData,
          url: response.url
        }));

        // Listen for response
        const handler = (event) => {
          if (event.detail.requestId === requestId) {
            window.removeEventListener('nullWalletPaymentResponse', handler);

            if (event.detail.approved && event.detail.signature) {
              console.log("NullPass: Payment approved, retrying request");

              // Retry original request with X-Payment header
              const newOptions = args[1] || {};
              newOptions.headers = newOptions.headers || {};
              if (newOptions.headers instanceof Headers) {
                newOptions.headers.append('X-Payment', event.detail.signature);
              } else {
                newOptions.headers['X-Payment'] = event.detail.signature;
              }
              args[1] = newOptions;

              resolve(originalFetch.apply(this, args));
            } else {
              console.log("NullPass: Payment rejected");
              resolve(response); // Return original 402
            }
          }
        };

        window.addEventListener('nullWalletPaymentResponse', handler);
      });
    }

    return response;
  };

  // Intercept XMLHttpRequest (Basic support)
  // Note: XHR interception is more complex and less common in modern dApps, 
  // but good for compatibility. Simplified here.
  const originalOpen = XMLHttpRequest.prototype.open;
  const originalSend = XMLHttpRequest.prototype.send;

  XMLHttpRequest.prototype.open = function (method, url, async, user, password) {
    this._url = url;
    this._method = method;
    return originalOpen.apply(this, arguments);
  };

  XMLHttpRequest.prototype.send = function (body) {
    const self = this;
    const originalOnReadyStateChange = self.onreadystatechange;

    self.onreadystatechange = function () {
      if (self.readyState === 4 && self.status === 402) {
        console.log("NullPass: Intercepted XHR 402");
        // XHR retry logic is complex due to state. 
        // For now, we log it. Full implementation would require 
        // reconstructing the XHR object.
        // Most modern implementations use fetch.
      }
      if (originalOnReadyStateChange) {
        originalOnReadyStateChange.apply(this, arguments);
      }
    };

    return originalSend.apply(this, arguments);
  };

})();
