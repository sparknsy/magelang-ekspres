// ================================================================================================
// FIREBASE AUTHENTICATION SDK (v10+ MODULAR)
// MAGELANG EKSPRES - SISTEM AUTENTIKASI RESMI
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
  console.log("%c[Firebase Auth] Firebase v10+ Modular siap & aktif untuk Magelang Ekspres", "color:#10b981;font-weight:bold;");
} catch (initErr) {
  console.error("[Firebase Auth] Inisialisasi Firebase gagal:", initErr);
}

// 3. PENANGANAN PESAN ERROR RAMAH PENGGUNA
export function getFriendlyErrorMessage(errorCode, defaultMsg = "Terjadi kendala pada sistem autentikasi.") {
  switch (errorCode) {
    case 'auth/user-not-found':
      return 'Mohon maaf, alamat email Anda belum terdaftar. Silakan mendaftar akun terlebih dahulu atau masuk menggunakan Google.';
    case 'auth/wrong-password':
      return 'Kata sandi yang Anda masukkan salah. Silakan coba kembali atau gunakan fitur Lupa Sandi.';
    case 'auth/invalid-credential':
      return 'Mohon maaf, email belum terdaftar atau kata sandi tidak cocok. Silakan mendaftar akun terlebih dahulu atau periksa kembali data Anda.';
    case 'auth/email-already-in-use':
      return 'Alamat email ini sudah terdaftar. Silakan langsung masuk ke akun Anda.';
    case 'auth/invalid-email':
      return 'Format alamat email tidak valid. Pastikan penulisan email benar (contoh: nama@gmail.com).';
    case 'auth/weak-password':
      return 'Kata sandi terlalu pendek/lemah. Gunakan minimal 6 karakter kombinasi huruf dan angka.';
    case 'auth/unauthorized-domain':
      return 'Domain / IP saat ini belum terdaftar di Firebase Authorized Domains. Silakan buka melalui http://localhost:8080/portal-web/ atau daftar menggunakan email.';
    case 'auth/popup-closed-by-user':
    case 'auth/cancelled-popup-request':
      return '';
    case 'auth/popup-blocked':
      return 'Pop-up login Google diblokir oleh peramban (browser). Harap izinkan pop-up untuk situs ini.';
    case 'auth/account-exists-with-different-credential':
      return 'Akun dengan email ini sudah terdaftar dengan metode autentikasi lain.';
    case 'auth/network-request-failed':
      return 'Gagal terhubung ke server Firebase. Harap periksa koneksi internet Anda.';
    case 'auth/too-many-requests':
      return 'Terlalu banyak percobaan masuk yang gagal. Akses ditangguhkan sementara demi keamanan akun. Coba lagi nanti.';
    case 'auth/operation-not-allowed':
      return 'Metode autentikasi ini belum diaktifkan di Firebase Console. Pastikan Google Sign-In & Email/Password telah di-Enable.';
    case 'auth/invalid-api-key':
      return 'Kunci API Firebase belum valid atau memerlukan aktivasi di Firebase Console.';
    default:
      return defaultMsg;
  }
}

// 4. SINKRONISASI PENGGUNA KE BACKEND DATABASE LOKAL MAGELANG EKSPRES
async function syncUserToLocalBackend(userData) {
  try {
    const apiBase = (window.APP_CONFIG && window.APP_CONFIG.API_BASE_URL)
      ? window.APP_CONFIG.API_BASE_URL.replace(/\/api\/?$/, '')
      : (window.location.port === '8080' ? '' : 'http://192.168.1.9:8080');

    const res = await fetch(apiBase + '/api/auth/google', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({
        uid: userData.uid,
        email: userData.email,
        full_name: userData.displayName || (userData.email ? userData.email.split('@')[0] : 'Pembaca ME'),
        photo_url: userData.photoURL || '',
        auth_provider: 'google'
      })
    });
    const result = await res.json();
    return result;
  } catch (err) {
    console.warn("[Firebase Auth] Sinkronisasi ke backend lokal offline, data tersimpan di client:", err);
    return null;
  }
}

// 5. FITUR 1: GOOGLE SIGN-IN RESMI (POPUP ASLI GOOGLE)
export async function signInWithGoogleAccount() {
  if (!auth) {
    return { success: false, message: 'Firebase Auth belum terinisialisasi. Periksa konfigurasi firebase.' };
  }
  try {
    const result = await signInWithPopup(auth, googleProvider);
    const user = result.user;

    const sessionData = {
      uid: user.uid,
      name: user.displayName || (user.email ? user.email.split('@')[0] : 'Pembaca Setia'),
      email: user.email || '',
      photoURL: user.photoURL || '',
      is_subscribed: false,
      is_vip: false,
      auth_provider: 'google'
    };

    // Langsung simpan ke client session & window.readerUser SECARA INSTAN
    localStorage.setItem('me_reader_user', JSON.stringify(sessionData));
    localStorage.setItem('me_reader_session', JSON.stringify(sessionData));
    window.readerUser = sessionData;

    // Lakukan update UI langsung agar cepat kilat
    if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
    if (typeof window.closeAuthModal === 'function') window.closeAuthModal();
    window.dispatchEvent(new CustomEvent('readerAuthStateChanged', { detail: { user: sessionData } }));

    // Sinkronkan ke database lokal backend PHP secara asynchronous (background non-blocking)
    syncUserToLocalBackend({
      uid: user.uid,
      email: user.email,
      displayName: sessionData.name,
      photoURL: user.photoURL || ''
    }).then(syncRes => {
      if (syncRes && syncRes.data && syncRes.data.user) {
        if (syncRes.data.user.is_subscribed) {
          sessionData.is_subscribed = true;
          sessionData.is_vip = true;
          localStorage.setItem('me_reader_user', JSON.stringify(sessionData));
          localStorage.setItem('me_reader_session', JSON.stringify(sessionData));
          window.readerUser = sessionData;
          if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
          window.dispatchEvent(new CustomEvent('readerAuthStateChanged', { detail: { user: sessionData } }));
        }
      }
    }).catch(e => console.warn('[Firebase Auth] Backend sync:', e));

    return { 
      success: true, 
      user: sessionData, 
      message: `Login Google Berhasil! Selamat datang, ${sessionData.name}.` 
    };
  } catch (error) {
    if (error && (error.code === 'auth/popup-closed-by-user' || error.code === 'auth/cancelled-popup-request')) {
      return { success: false, cancelled: true, code: error.code, message: '' };
    }
    console.error("[Firebase Auth] Google Sign-In Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 6. FITUR 2: LOGIN RESMI VIA EMAIL & PASSWORD (FIREBASE AUTH)
export async function signInWithEmailPassword(email, password) {
  if (!auth) {
    return { success: false, message: 'Firebase Auth belum terinisialisasi.' };
  }
  try {
    const credential = await signInWithEmailAndPassword(auth, email, password);
    const user = credential.user;

    const sessionData = {
      uid: user.uid,
      name: user.displayName || (user.email ? user.email.split('@')[0] : 'Pembaca Setia'),
      email: user.email,
      photoURL: user.photoURL || '',
      is_subscribed: false,
      is_vip: false,
      auth_provider: 'password'
    };

    localStorage.setItem('me_reader_user', JSON.stringify(sessionData));
    localStorage.setItem('me_reader_session', JSON.stringify(sessionData));
    window.readerUser = sessionData;

    if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
    if (typeof window.closeAuthModal === 'function') window.closeAuthModal();

    return { 
      success: true, 
      user: sessionData, 
      message: `Selamat datang kembali, ${sessionData.name}!` 
    };
  } catch (error) {
    console.error("[Firebase Auth] Email Login Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 7. FITUR 3: REGISTRASI BARU EMAIL & PASSWORD RESMI (FIREBASE AUTH)
export async function registerWithEmailPassword(email, password, fullName) {
  if (!auth) {
    return { success: false, message: 'Firebase Auth belum terinisialisasi.' };
  }
  try {
    const credential = await createUserWithEmailAndPassword(auth, email, password);
    const user = credential.user;

    if (fullName) {
      try {
        await updateProfile(user, { displayName: fullName });
      } catch (profErr) {
        console.warn("[Firebase Auth] Update profile:", profErr);
      }
    }

    const sessionData = {
      uid: user.uid,
      name: fullName || (user.email ? user.email.split('@')[0] : 'Pembaca Setia'),
      email: user.email,
      photoURL: '',
      is_subscribed: false,
      is_vip: false,
      auth_provider: 'password'
    };

    localStorage.setItem('me_reader_user', JSON.stringify(sessionData));
    localStorage.setItem('me_reader_session', JSON.stringify(sessionData));
    window.readerUser = sessionData;

    if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
    if (typeof window.closeAuthModal === 'function') window.closeAuthModal();

    // Sinkronkan ke database lokal di background
    syncUserToLocalBackend({
      uid: user.uid,
      email: user.email,
      displayName: sessionData.name,
      photoURL: ''
    }).catch(e => console.warn('[Firebase Auth] Register sync:', e));

    return { 
      success: true, 
      user: sessionData, 
      message: `Pendaftaran berhasil! Akun ${email} telah aktif.` 
    };
  } catch (error) {
    console.error("[Firebase Auth] Register Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 8. FITUR 4: LUPA KATA SANDI - KIRIM EMAIL PEMULIHAN RESMI KE GMAIL VIA FIREBASE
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
      message: `Email resmi pemulihan kata sandi telah dikirim ke "${email}". Silakan periksa kotak masuk atau spam di Gmail Anda dan klik tautan untuk menyetel kata sandi baru.`
    };
  } catch (error) {
    console.error("[Firebase Auth] Password Reset Error:", error);
    return { 
      success: false, 
      code: error.code, 
      message: getFriendlyErrorMessage(error.code, error.message) 
    };
  }
}

// 9. FITUR 5: LOGOUT PENGGUNA RESMI DARI FIREBASE
export async function signOutFromFirebase() {
  if (auth) {
    try {
      await signOut(auth);
    } catch (e) {
      console.warn("SignOut Firebase warning:", e);
    }
  }
  window.readerUser = null;
  localStorage.removeItem('me_reader_user');
  localStorage.removeItem('me_reader_session');
  if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
  if (typeof window.renderArticles === 'function' && window.currentArticles) window.renderArticles(window.currentArticles);
  if (typeof window.renderAllEpaperCarousels === 'function') window.renderAllEpaperCarousels();
  return { success: true, message: 'Anda telah keluar dari akun.' };
}

// 10. FITUR 6: REALTIME AUTH STATE LISTENER (onAuthStateChanged)
export function initFirebaseAuthStateObserver() {
  if (!auth) return;

  onAuthStateChanged(auth, (user) => {
    if (user) {
      console.log(`[Firebase Auth Observer] Sesi aktif terdeteksi: ${user.email} (${user.uid})`);
      
      const stored = localStorage.getItem('me_reader_user');
      let currentSession = {};
      try {
        if (stored) currentSession = JSON.parse(stored);
      } catch (e) {}

      currentSession.uid = user.uid;
      currentSession.email = user.email || currentSession.email || '';
      currentSession.name = user.displayName || currentSession.name || (user.email ? user.email.split('@')[0] : 'Pembaca ME');
      currentSession.photoURL = user.photoURL || currentSession.photoURL || '';
      currentSession.auth_provider = currentSession.auth_provider || 'google';
      if (typeof currentSession.is_subscribed === 'undefined') currentSession.is_subscribed = false;
      if (typeof currentSession.is_vip === 'undefined') currentSession.is_vip = false;

      window.readerUser = currentSession;
      localStorage.setItem('me_reader_user', JSON.stringify(currentSession));
      localStorage.setItem('me_reader_session', JSON.stringify(currentSession));

      if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
      window.dispatchEvent(new CustomEvent('readerAuthStateChanged', { detail: { user: currentSession } }));
    } else {
      console.log("[Firebase Auth Observer] Tidak ada sesi login aktif di Firebase");
    }
  });
}

// Jalankan realtime observer saat script dimuat
initFirebaseAuthStateObserver();

// FITUR UTAMA: HANDLE GOOGLE LOGIN (STANDAR RESMI FIREBASE)
export async function handleGoogleLogin(buttonElement) {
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
      if (typeof window.closeAuthModal === 'function') window.closeAuthModal();
      if (typeof window.syncUserAuthUI === 'function') window.syncUserAuthUI();
      window.dispatchEvent(new CustomEvent('readerAuthStateChanged', { detail: { user: res.user } }));
      if (typeof window.renderArticles === 'function') {
        const arts = window.currentArticles || window.allArticles;
        if (arts && arts.length) window.renderArticles(arts);
      }
      if (typeof window.renderAllEpaperCarousels === 'function') window.renderAllEpaperCarousels();
    } else if (!res || !res.cancelled) {
      const msg = (res && res.message) ? res.message : '';
      if (msg) {
        const alertBox = document.getElementById('loginAlertBox') || document.getElementById('registerAlertBox');
        if (alertBox) {
          alertBox.textContent = msg;
          alertBox.className = 'p-3 rounded-xl text-xs font-medium bg-rose-50 text-rose-700 border border-rose-200 block';
        }
      }
    }
    return res;
  } catch (err) {
    console.error('[Firebase Auth] Error login Google:', err);
    if (typeof window.showToast === 'function') window.showToast('Gagal login Google: ' + err.message, 'danger');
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
  registerWithEmailPassword,
  sendFirebasePasswordReset,
  signOutFromFirebase,
  getFriendlyErrorMessage
};

// AUTO-ATTACH EVENT LISTENER KE ELEMEN TOMBOL DI HTML
if (typeof document !== 'undefined') {
  const attachGoogleButtonEvents = () => {
    document.querySelectorAll('#btnGoogleSignInLogin, #btnGoogleSignInRegister, .btn-google-login').forEach(b => {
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

// Dispatch event siap dipakai untuk skrip inline
window.dispatchEvent(new CustomEvent('firebaseAuthReady', { detail: { auth } }));
