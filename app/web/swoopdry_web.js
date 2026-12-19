// Browser helpers for the Swoopdry web app (book.swoopdry.in), called from
// Dart through dart:js_interop (lib/platform/web_env_web.dart).
//
// Push uses OneSignal Web SDK v16. On iPhone, web push only works on iOS 16.4+
// and only after the site is added to the Home Screen; Safari tabs can't
// receive pushes.
(function () {
  var SDK = 'https://cdn.onesignal.com/sdks/web/v16/OneSignalSDK.page.js';
  var sdkLoading = false;
  window.OneSignalDeferred = window.OneSignalDeferred || [];

  // Runs fn(OneSignal) once the SDK has loaded; resolves with its result.
  function withOneSignal(fn) {
    return new Promise(function (resolve, reject) {
      window.OneSignalDeferred.push(function (OneSignal) {
        Promise.resolve().then(function () { return fn(OneSignal); }).then(resolve, reject);
      });
    });
  }

  window.swoopdryWeb = {
    isIos: function () {
      var ua = navigator.userAgent || '';
      // iPadOS reports itself as a Mac; touch points give it away.
      return /iPhone|iPad|iPod/.test(ua) || (/Macintosh/.test(ua) && navigator.maxTouchPoints > 1);
    },

    isStandalone: function () {
      return window.navigator.standalone === true ||
        (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches);
    },

    pushSupported: function () {
      return 'Notification' in window && 'serviceWorker' in navigator && 'PushManager' in window;
    },

    // 'default' (not asked yet), 'granted', 'denied' or 'unsupported'.
    pushPermission: function () {
      return ('Notification' in window) ? Notification.permission : 'unsupported';
    },

    initPush: function (appId) {
      if (!appId || sdkLoading || !this.pushSupported()) return;
      sdkLoading = true;
      window.OneSignalDeferred.push(function (OneSignal) {
        return OneSignal.init({
          appId: appId,
          serviceWorkerPath: 'OneSignalSDKWorker.js',
          serviceWorkerParam: { scope: '/' },
          allowLocalhostAsSecureOrigin: true,
          // We show our own "Turn on" banner; no OneSignal bell or slidedown.
          notifyButton: { enable: false },
          promptOptions: { autoPrompt: false },
        });
      });
      var s = document.createElement('script');
      s.src = SDK;
      s.defer = true;
      document.head.appendChild(s);
    },

    // Links this browser to the Swoopdry user, so the backend can push to
    // them by user id (OneSignal "external id").
    loginPush: function (userId, role) {
      if (!sdkLoading) return Promise.resolve();
      return withOneSignal(function (OneSignal) {
        return OneSignal.login(String(userId)).then(function () {
          if (role) OneSignal.User.addTag('role', String(role));
        });
      }).catch(function (e) { console.warn('push login failed', e); });
    },

    logoutPush: function () {
      if (!sdkLoading) return Promise.resolve();
      return withOneSignal(function (OneSignal) { return OneSignal.logout(); })
        .catch(function (e) { console.warn('push logout failed', e); });
    },

    // Must run from a tap (Safari only shows the prompt on a user gesture).
    // Resolves true when notifications are allowed.
    optInPush: function () {
      if (!sdkLoading) return Promise.resolve(false);
      return withOneSignal(function (OneSignal) {
        return OneSignal.Notifications.requestPermission().then(function () {
          if (OneSignal.Notifications.permission) {
            return OneSignal.User.PushSubscription.optIn().then(function () { return true; });
          }
          return false;
        });
      }).catch(function (e) { console.warn('push opt-in failed', e); return false; });
    },
  };
})();
