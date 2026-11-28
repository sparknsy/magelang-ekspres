// ================================================================================================
// FIREBASE AUTHENTICATION SDK (v10+ MODULAR)
// MAGELANG EKSPRES - KONFIGURASI RESMI FIREBASE
// ================================================================================================

import { initializeApp, getApps, getApp } from "https://www.gstatic.com/firebasejs/10.14.1/firebase-app.js";
import { 
  getAuth, 
  signInWithPopup, 
  GoogleAuthProvider, 
  signInWithEmailAndPassword, 
  createUserWithEmailAndPassword, 
  sendPasswordResetEmail, 
  onAuthStateChanged, 
  signOut,
  updateProfile 
} from "https://www.gstatic.com/firebasejs/10.14.1/firebase-auth.js";

// Konfigurasi Firebase aplikasi web Magelang Ekspres resmi dari Firebase Console
export const firebaseConfig = {
  apiKey: "AIzaSyBWE_auug5WUJV5dNdV4FJH3Yvh3FmeUBo",
  authDomain: "magelang-ekspres.firebaseapp.com",
  projectId: "magelang-ekspres",
  storageBucket: "magelang-ekspres.firebasestorage.app",
  messagingSenderId: "727257352191",
  appId: "1:727257352191:web:57ff7cecacfb40493b09CA",
  measurementId: "G-DW1DEN6BC7"
};

export const activeCfg = firebaseConfig;

// Inisialisasi Firebase App & Auth
export const app = getApps().length === 0 ? initializeApp(firebaseConfig) : getApp();
export const auth = getAuth(app);

// Provider Akun Google Resmi
export const googleProvider = new GoogleAuthProvider();
googleProvider.setCustomParameters({ prompt: 'select_account' });

// Fungsi Login Google Resmi
export function handleGoogleLogin() {
  const provider = new GoogleAuthProvider();
  provider.setCustomParameters({ prompt: 'select_account' });
  return signInWithPopup(auth, provider)
    .then((result) => {
      console.log("Login Google Berhasil:", result.user.email);
      return result;
    })
    .catch((error) => {
      console.error("Error login:", error.message);
      throw error;
    });
}

if (typeof window !== 'undefined') {
  window.handleGoogleLogin = handleGoogleLogin;
  window.handleGoogleSignIn = handleGoogleLogin;
}

export {
  signInWithPopup,
  GoogleAuthProvider,
  signInWithEmailAndPassword,
  createUserWithEmailAndPassword,
  sendPasswordResetEmail,
  onAuthStateChanged,
  signOut,
  updateProfile
};
