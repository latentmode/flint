import React from "react";

interface FlintLogoProps {
  size?: number;
  raysLit?: boolean;
  className?: string;
}

export const FlintLogo: React.FC<FlintLogoProps> = ({
  size = 18,
  raysLit = true,
  className = "",
}) => (
  <img
    src="./flint.svg"
    alt=""
    width={size}
    height={size}
    className={className}
    style={{ filter: raysLit ? "none" : "saturate(0.65)" }}
  />
);
