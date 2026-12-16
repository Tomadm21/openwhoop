const orbit = document.querySelector('.orbit g');
for (let i = 0; i < 30; i++) {
  const ellipse = document.createElementNS('http://www.w3.org/2000/svg', 'ellipse');
  ellipse.setAttribute('cx', 800);
  ellipse.setAttribute('cy', 320);
  ellipse.setAttribute('rx', 795 - i * 7);
  ellipse.setAttribute('ry', 80 + i * 6);
  ellipse.setAttribute('transform', 'rotate(' + (i * .68 - 12) + ' 800 320)');
  ellipse.setAttribute('pathLength', 1);
  ellipse.style.animationDelay = i * 24 + 'ms';
  orbit.append(ellipse);
}
