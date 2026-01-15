// GSAP Animations
document.addEventListener('DOMContentLoaded', () => {
    gsap.registerPlugin(ScrollTrigger);

    // Hero Entry Animation
    const tl = gsap.timeline({ defaults: { ease: "power4.out" } });

    tl.to(".hero-content", {
        opacity: 1,
        y: 0,
        duration: 1.2,
        delay: 0.2
    })
    .to(".hero-image", {
        opacity: 1,
        scale: 1,
        x: 0,
        duration: 1.5
    }, "-=0.8");

    // Nav Background change on scroll
    window.addEventListener('scroll', () => {
        const nav = document.querySelector('nav');
        if (window.scrollY > 50) {
            nav.classList.add('py-4');
            nav.classList.remove('py-0');
            nav.style.background = 'rgba(10, 10, 10, 0.9)';
        } else {
            nav.classList.remove('py-4');
            nav.classList.add('py-0');
            nav.style.background = 'rgba(10, 10, 10, 0.8)';
        }
    });

    // Parallax effect for hero background blobs
    document.addEventListener('mousemove', (e) => {
        const { clientX, clientY } = e;
        const xPos = (clientX / window.innerWidth - 0.5) * 40;
        const yPos = (clientY / window.innerHeight - 0.5) * 40;

        gsap.to(".hero-image", {
            rotationY: xPos / 2,
            rotationX: -yPos / 2,
            duration: 0.5
        });
    });

    // Scroll Animations for sections
    const sections = ['#features', '#demo', '#ai-tech'];
    
    sections.forEach(section => {
        gsap.from(`${section} .max-w-7xl > *`, {
            scrollTrigger: {
                trigger: section,
                start: "top 80%",
                toggleActions: "play none none none"
            },
            y: 50,
            opacity: 0,
            duration: 1,
            stagger: 0.2,
            ease: "power3.out"
        });
    });

    // Specific animation for 'How It Works'
    gsap.from("#how-it-works .text-center", {
        scrollTrigger: {
            trigger: "#how-it-works",
            start: "top 80%"
        },
        y: 30,
        opacity: 0,
        duration: 0.8
    });

    gsap.from(".step-card", {
        scrollTrigger: {
            trigger: "#how-it-works",
            start: "top 60%"
        },
        y: 40,
        opacity: 0,
        duration: 0.8,
        stagger: 0.2,
        ease: "power2.out",
        clearProps: "all" // Ensures elements stay visible after animation
    });

    // Refresh ScrollTrigger after all assets load
    window.addEventListener('load', () => {
        ScrollTrigger.refresh();
    });

    // Swipe Demo Logic
    const card = document.getElementById('swipe-card');
    const likeLabel = document.getElementById('like-label');
    const nopeLabel = document.getElementById('nope-label');
    let isDragging = false;
    let startX = 0;
    let currentX = 0;

    const handleStart = (e) => {
        isDragging = true;
        startX = e.type.includes('mouse') ? e.pageX : e.touches[0].pageX;
        card.style.transition = 'none';
    };

    const handleMove = (e) => {
        if (!isDragging) return;
        const x = e.type.includes('mouse') ? e.pageX : e.touches[0].pageX;
        currentX = x - startX;
        
        const rotation = currentX / 10;
        const opacity = Math.min(Math.abs(currentX) / 100, 1);
        
        gsap.set(card, {
            x: currentX,
            rotation: rotation,
        });

        if (currentX > 0) {
            gsap.set(likeLabel, { opacity: opacity });
            gsap.set(nopeLabel, { opacity: 0 });
        } else {
            gsap.set(nopeLabel, { opacity: opacity });
            gsap.set(likeLabel, { opacity: 0 });
        }
    };

    const handleEnd = () => {
        if (!isDragging) return;
        isDragging = false;

        if (Math.abs(currentX) > 150) {
            // Swipe away
            const direction = currentX > 0 ? 1 : -1;
            gsap.to(card, {
                x: direction * 500,
                opacity: 0,
                duration: 0.5,
                onComplete: () => {
                    // Reset card after small delay
                    setTimeout(() => {
                        gsap.set(card, { x: 0, rotation: 0, opacity: 1 });
                        gsap.set([likeLabel, nopeLabel], { opacity: 0 });
                        currentX = 0;
                    }, 500);
                }
            });
        } else {
            // Snap back
            gsap.to(card, {
                x: 0,
                rotation: 0,
                duration: 0.5,
                ease: "elastic.out(1, 0.5)"
            });
            gsap.to([likeLabel, nopeLabel], { opacity: 0, duration: 0.3 });
        }
    };

    card.addEventListener('mousedown', handleStart);
    card.addEventListener('touchstart', handleStart);
    window.addEventListener('mousemove', handleMove);
    window.addEventListener('touchmove', handleMove);
    window.addEventListener('mouseup', handleEnd);
    window.addEventListener('touchend', handleEnd);
});
