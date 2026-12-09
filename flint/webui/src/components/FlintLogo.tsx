import React from "react";

interface FlintLogoProps {
  size?: number;
  raysLit?: boolean;
  className?: string;
}

/**
 * Crisp geometric Flint mark: hollow rounded triangle + three spark rays above apex.
 */
export const FlintLogo: React.FC<FlintLogoProps> = ({
  size = 18,
  raysLit = true,
  className = "",
}) => {
  return (
    <svg
      width={size}
      height={size}
      viewBox="0 0 100 100"
      fill="none"
      xmlns="http://www.w3.org/2000/svg"
      className={className}
      aria-hidden="true"
    >
      <g
        stroke="#FA9E26"
        strokeWidth="9.5"
        strokeLinecap="round"
        opacity={raysLit ? 1 : 0.85}
      >
        <line x1="50" y1="11" x2="50" y2="29" />
        <line x1="31.5" y1="22" x2="40.5" y2="33.5" />
        <line x1="68.5" y1="22" x2="59.5" y2="33.5" />
      </g>
      <path
        d="M50 45 L79 88 L21 88 Z"
        stroke="currentColor"
        strokeWidth="9.5"
        strokeLinejoin="round"
        strokeLinecap="round"
      />
    </svg>
  );
};
