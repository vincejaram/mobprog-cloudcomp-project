importScripts("https://www.gstatic.com/firebasejs/10.12.2/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/10.12.2/firebase-messaging-compat.js");

firebase.initializeApp({
    apiKey: "AIzaSyDmNF46caT60_o9rRhWEAGl_xPyYyJMmSc",
    authDomain: "buddy-system-b9b19.firebaseapp.com",
    projectId: "buddy-system-b9b19",
    storageBucket: "buddy-system-b9b19.firebasestorage.app",
    messagingSenderId: "938650343940",
    appId: "1:938650343940:web:4d679431a7c379e8e53351",
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((payload) => {
  const title = payload.notification?.title ?? payload.data?.title ?? "BuddySystem";
  const options = {
    body: payload.notification?.body ?? payload.data?.body ?? "",
    icon: "/icons/Icon-192.png",
    data: payload.data
  };
  self.registration.showNotification(title, options);
});