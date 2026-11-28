<?php
$dirs = [
    __DIR__ . '/../../assets/images',
    __DIR__ . '/../../mobile/assets/images'
];

foreach ($dirs as $dir) {
    if (!is_dir($dir)) {
        mkdir($dir, 0777, true);
    }
}

// Create a nice branded image for Magelang Ekspres
$width = 512;
$height = 512;
$image = imagecreatetruecolor($width, $height);

// Enable alpha blending
imagealphablending($image, true);
imagesavealpha($image, true);

// Background
$bg = imagecolorallocate($image, 16, 42, 67); // #102A43 navy
imagefill($image, 0, 0, $bg);

// Draw inner rounded-rect or rectangle
$red = imagecolorallocate($image, 186, 37, 37); // #BA2525 red
$white = imagecolorallocate($image, 255, 255, 255);
$gray = imagecolorallocate($image, 148, 163, 184);

// Draw badge
imagefilledrectangle($image, 40, 40, 472, 472, imagecolorallocate($image, 12, 74, 110));

// Draw decorative accents
imagefilledrectangle($image, 60, 60, 452, 120, $red);

// Text
$fontFile = 'C:\\Windows\\Fonts\\arialbd.ttf';
if (file_exists($fontFile)) {
    // Large "ME" monogram
    imagettftext($image, 140, 0, 140, 310, $white, $fontFile, "ME");
    // "MAGELANG EKSPRES"
    imagettftext($image, 28, 0, 75, 410, $white, $fontFile, "MAGELANG EKSPRES");
    imagettftext($image, 14, 0, 110, 445, $gray, $fontFile, "HARIAN PAGI & E-PAPER DIGITAL");
} else {
    // Fallback standard text
    imagestring($image, 5, 180, 240, "MAGELANG EKSPRES", $white);
}

foreach ($dirs as $dir) {
    imagepng($image, $dir . '/logo.png');
    // Also save JPG
    $jpgImage = imagecreatetruecolor($width, $height);
    imagecopy($jpgImage, $image, 0, 0, 0, 0, $width, $height);
    imagejpeg($jpgImage, $dir . '/logo.jpg', 95);
    imagedestroy($jpgImage);
    
    // Also create app_icon.png
    imagepng($image, $dir . '/app_icon.png');
}

imagedestroy($image);
echo "SUCCESS: Logos created in both directories\n";

