// ================================================================================================
// FIREBASE AUTHENTICATION SDK (v10+ MODULAR) - ADMIN MAGELANG EKSPRES
// Google Sign-In, Email/Password, Password Reset via Gmail, & Realtime Session Listener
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

// 1. KUNCI KONFIGURASI FIREBASE RESMI MAGELANG EKSPRES
export const firebaseConfig = {
  apiKey: "AIzaSyBWE_auug5WUJV5dNdV4FJH3Yvh3FmeUBo",
  authDomain: "magelang-ekspres.firebaseapp.com",
  projectId: "magelang-ekspres",
  storageBucket: "magelang-ekspres.firebasestorage.app",
  messagingSenderId: "727257352191",
  appId: "1:727257352191:web:57ff7cecacfb40493b09CA",
  measurementId: "G-DW1DEN6BC7"
};

// Cek jika pengguna mengatur konfigurasi kustom via localStorage
function getActiveFirebaseConfig() {
  try {
    const custom = localStorage.getItem('me_firebase_custom_config');
    if (custom) {
      const parsed = JSON.parse(custom);
      return Object.assign({}, firebaseConfig, parsed);
    }
  } catch (e) {
    console.warn("Gagal membaca me_firebase_custom_config:", e);
  }
  return firebaseConfig;
}

// 2. INISIALISASI FIREBASE APP & AUTH
export const activeCfg = getActiveFirebaseConfig();
let app = null;
let auth = null;
let googleProvider = null;

try {
  app = getApps().length === 0 ? initializeApp(activeCfg) : getApp();
  auth = getAuth(app);

  googleProvider = new GoogleAuthProvider();
  googleProvider.setCustomParameters({ prompt: 'select_account' });
  console.log("%c[Firebase Auth Admin] Firebase v10+ Modular siap & aktif untuk Dashboard Admin", "color:#10b981;font-weight:bold;");
} catch (initErr) {
  console.error("[Firebase Auth Admin] Inisialisasi Firebase gagal:", initErr);
}

// 3. PENANGANAN PESAN ERROR RAMAH PENGGUNA
export function getFriendlyErrorMessage(errorCode, defaultMsg = "Terjadi kendala pada sistem autentikasi.") {
  switch (errorCode) {
    case 'auth/user-not-found':
      return 'Alamat email staf belum terdaftar di sistem Firebase.';
    case 'auth/wrong-password':
      return 'Kata sandi salah. Silakan periksa kembali.';
    case 'auth/invalid-credential':
      return 'Kombinasi email atau kata sandi tidak cocok.';
    case 'auth/popup-closed-by-user':
      return 'Jendela pop-up login Google ditutup sebelum selesai.';
    case 'auth/cancelled-popup-request':
      return 'Proses pop-up dibatalkan.';
    case 'auth/popup-blocked':
      return 'Pop-up login Google diblokir browser. Izinkan pop-up untuk situs ini.';
    case 'auth/network-request-failed':
      return 'Gagal terhubung ke server Firebase. Periksa koneksi internet.';
    case 'auth/too-many-requests':
      return 'Terlalu banyak percobaan masuk. Coba beberapa saat lagi.';
    case 'auth/operation-not-allowed':
      return 'Google Sign-In belum diaktifkan di Firebase Console.';
    default:
      return defaultMsg;
  }
}

// 4. GOOGLE SIGN-IN RESMI (POPUP ASLI GOOGLE)
export async function signInWithGoogleAccount() {
  if (!auth) {
    return { success: false, message: 'Firebase Auth belum terinisialisasi.' };
  }
  try {
    const result = await signInWithPopup(auth, googleProvider);
    const user = result.user;

    const sessionData = {
      uid: user.uid,
      name: user.displayName || user.email.split('@')[0],
      email: user.email,
      photoURL: user.photoURL || '',
      role: 'superadmin',
      position: 'Super Admin',
      auth_provider: 'google'
    };

    return { 
      success: true, 
      user: sessionData, 
      message: `Login Google Berhasil! Selamat bertugas, ${sessionData.name}.` 
    };
  } catch (error) {
    console.error("[Firebase Auth Admin] Google Sign-In Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 5. LOGIN RESMI VIA EMAIL & PASSWORD (FIREBASE AUTH)
export async function signInWithEmailPassword(email, password) {
  if (!auth) {
    return { success: false, message: 'Firebase Auth belum terinisialisasi.' };
  }
  try {
    const credential = await signInWithEmailAndPassword(auth, email, password);
    const user = credential.user;

    const sessionData = {
      uid: user.uid,
      name: user.displayName || user.email.split('@')[0],
      email: user.email,
      photoURL: user.photoURL || '',
      auth_provider: 'password'
    };

    return { 
      success: true, 
      user: sessionData, 
      message: `Selamat datang kembali, ${sessionData.name}!` 
    };
  } catch (error) {
    console.error("[Firebase Auth Admin] Email Login Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 6. LUPA KATA SANDI - KIRIM EMAIL PEMULIHAN RESMI KE GMAIL VIA FIREBASE
export async function sendFirebasePasswordReset(email) {
  if (!auth) {
    return { success: false, message: 'Firebase Auth belum terinisialisasi.' };
  }
  if (!email || !email.includes('@')) {
    return { success: false, message: 'Masukkan alamat email Gmail yang valid.' };
  }
  try {
    await sendPasswordResetEmail(auth, email);
    return {
      success: true,
      message: `Email pemulihan kata sandi telah dikirim ke "${email}". Silakan periksa kotak masuk Gmail Anda.`
    };
  } catch (error) {
    console.error("[Firebase Auth Admin] Password Reset Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 7. LOGOUT PENGGUNA RESMI DARI FIREBASE
export async function signOutFromFirebase() {
  if (auth) {
    try {
      await signOut(auth);
    } catch (e) {
      console.warn("SignOut Firebase warning:", e);
    }
  }
  return { success: true, message: 'Anda telah keluar dari akun Firebase.' };
}

// 8. REALTIME AUTH STATE LISTENER (onAuthStateChanged)
export function initFirebaseAuthStateObserver() {
  if (!auth) return;
  onAuthStateChanged(auth, (user) => {
    if (user) {
      console.log(`[Firebase Auth Admin] Sesi aktif terdeteksi: ${user.email} (${user.uid})`);
    } else {
      console.log("[Firebase Auth Admin] Tidak ada sesi login aktif di Firebase");
    }
  });
}

initFirebaseAuthStateObserver();

// FITUR UTAMA: HANDLE GOOGLE LOGIN ADMIN
export async function handleGoogleLogin(buttonElement) {
  if (typeof window.handleAdminGoogleSignIn === 'function') {
    return window.handleAdminGoogleSignIn(buttonElement);
  }
  const btn = (buttonElement && buttonElement.nodeType) 
    ? buttonElement 
    : (typeof event !== 'undefined' && event && event.currentTarget ? event.currentTarget : null);
  const origHtml = btn ? btn.innerHTML : '';
  if (btn) {
    btn.disabled = true;
    btn.innerHTML = '<i class="fa-solid fa-circle-notch fa-spin mr-2"></i><span>Membuka Google...</span>';
  }
  try {
    const res = await signInWithGoogleAccount();
    if (res && res.success) {
      if (typeof window.showToast === 'function') {
        window.showToast(`Login Google Berhasil! Selamat datang, ${res.user.name}.`, 'success');
      }
    } else {
      const msg = (res && res.message) ? res.message : 'Login Google dibatalkan.';
      if (typeof window.showToast === 'function') window.showToast(msg, 'warning');
    }
    return res;
  } catch (err) {
    console.error('[Firebase Auth Admin] Error login Google:', err);
  } finally {
    if (btn) {
      btn.disabled = false;
      btn.innerHTML = origHtml;
    }
  }
}

// BIND GLOBAL KE WINDOW
window.handleGoogleLogin = handleGoogleLogin;
window.handleGoogleSignIn = handleGoogleLogin;

// EKSPOR GLOBAL KE WINDOW
window.FirebaseMEAuth = {
  app,
  auth,
  googleProvider,
  firebaseConfig: activeCfg,
  handleGoogleLogin,
  handleGoogleSignIn: handleGoogleLogin,
  signInWithGoogleAccount,
  signInWithEmailPassword,
  sendFirebasePasswordReset,
  signOutFromFirebase,
  getFriendlyErrorMessage
};

// AUTO-ATTACH EVENT LISTENER KE ELEMEN TOMBOL DI HTML
if (typeof document !== 'undefined') {
  const attachGoogleButtonEvents = () => {
    document.querySelectorAll('#btnAdminGoogleLogin, .btn-google-login').forEach(b => {
      b.onclick = (e) => {
        if (e) e.preventDefault();
        handleGoogleLogin(b);
      };
    });
  };
  if (document.readyState === 'loading') {
    document.addEventListener('DOMContentLoaded', attachGoogleButtonEvents);
  } else {
    attachGoogleButtonEvents();
  }
}

// Dispatch event siap dipakai
window.dispatchEvent(new CustomEvent('firebaseAuthReady', { detail: { auth } }));
